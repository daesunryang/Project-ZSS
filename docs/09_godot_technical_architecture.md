# 09. Godot 기술 아키텍처 명세

## 1. 기준 환경

- Godot 4.7.2 Stable.
- GDScript 2.0, 정적 타입 사용.
- PC 우선.
- 서버 빌드와 클라이언트 빌드를 같은 저장소에서 export.
- 버전 업그레이드는 ADR 및 전체 회귀 테스트 후 진행.

## 2. 아키텍처 원칙

- 기능별 모듈 분리.
- 게임 규칙은 UI/씬 표현과 분리.
- 서버 권한 서비스와 클라이언트 프레젠테이션 분리.
- 데이터 정의 Resource와 런타임 상태 분리.
- 이벤트/시그널은 과도한 전역 결합 없이 명시적인 경계에서 사용.
- 도메인 규칙은 단위 테스트할 수 있도록 가능한 한 순수 로직으로 작성.

## 3. 권장 폴더 구조

```text
res://
  scenes/
    main/
    player/
    npc/
    zombie/
    world/
    building/
    farming/
    livestock/
    ui/
  scripts/
    core/
    domain/
      survival/
      combat/
      inventory/
      npc/
      relationships/
      events/
      building/
      farming/
      livestock/
      shelter/
    services/
      world/
      navigation/
      multiplayer/
      save/
      audio/
    presentation/
    debug/
  resources/
    definitions/
      items/
      structures/
      crops/
      animals/
      personalities/
      recipes/
  data/
    tuning/
  tests/
    unit/
    integration/
    scenarios/
  assets/
    models/
    materials/
    textures/
    animations/
    audio/
```

## 4. 주요 서비스

- `GameBootstrap`: 서버/클라이언트 시작 및 초기화.
- `WorldService`: 셀/청크 상태와 월드 엔티티 인덱스.
- `WorldClock`: 월드 시간 및 시간 배율.
- `WeatherService`: 서버 권한 날씨.
- `EntityRegistry`: 안정 ID와 런타임 엔티티 조회.
- `NavigationService`: 경로 요청/갱신 스케줄.
- `NpcSimulationService`: 욕구/감정/행동 틱 스케줄링.
- `EventService`: 월드 사건 기록과 구독.
- `InventoryService`: 서버 권한 아이템 트랜잭션.
- `BuildingService`: 건축 검증/커밋.
- `SaveService`: 버전 저장/복구.
- `NetworkService`: 연결, RPC, 권한 검증, 복제.

전역 Autoload는 최소화한다. 서비스는 생성/수명 주기와 의존성이 명확해야 한다.

## 5. 씬 설계

- `Main.tscn`: 진입점 및 세션 구성.
- `GameWorld.tscn`: 현재 활성 월드 셀과 서비스 노드.
- `Player.tscn`: 입력/표현/로컬 UI 연결. 서버 권한 이동 상태는 별도 컨트롤러.
- `NpcCharacter.tscn`: 모델/애니메이션/충돌/프레젠테이션.
- `ZombieCharacter.tscn`: 좀비 표현과 서버 AI 연결.
- `BuildGhost.tscn`: 클라이언트 건축 프리뷰 전용.

노드 구성은 구현에 따라 조정 가능하나 도메인 규칙을 씬 트리 깊숙이 넣지 않는다.

## 6. 데이터 구조

- 정적 정의: `Resource` 하위 클래스(.tres) 우선.
- 동적 상태: 명시적 typed model 또는 직렬화 가능한 Dictionary/DTO.
- 네트워크 DTO와 저장 DTO를 게임 도메인 객체와 분리한다.
- 저장/네트워크에서 Node 참조를 전달하지 않는다.

## 7. AI/게임 시뮬레이션 주기

프레임 기반과 시뮬레이션 기반을 구분한다.
- `_process`: UI/시각 보간 등.
- `_physics_process`: 물리/캐릭터 이동.
- Simulation Scheduler: 서버 월드 시간 기반 욕구/AI/생산 업데이트.
- Event-driven update: 긴급 사건은 예약 주기를 기다리지 않고 처리.

대량 엔티티에 개별 Timer 노드를 무분별하게 생성하지 않는다. 중앙 스케줄러/버킷 방식으로 처리한다.

## 8. 네비게이션

- `NavigationRegion3D`/`NavigationServer3D` 기반.
- 구역별 NavigationRegion을 관리한다.
- 실시간 건축 변경에 대한 전체 메시 재생성을 피한다.
- 경로 요청은 우선순위와 빈도 제한을 가진다.
- 경로 실패 시 재시도, 대체 목적지, 행동 중단을 명시한다.

P3-6의 좀비 초기 구현은 아래의 장기 `NavigationServer3D` 방향과 별개로, 이미 확정된 건축 타일/변에 맞춘 순수 GDScript 제한 A*를 사용한다(§15.6). 전체 맵 메시를 만들거나 갱신하지 않으며 탐색이 만난 변만 현재 건축 상태에 조회한다. 일반 NPC와 지형 내비게이션을 이 방식으로 확정한 것은 아니다.

## 9. 렌더링/성능

- LOD/HLOD, occlusion culling, MultiMesh 검토.
- 정적 반복 오브젝트는 배칭/멀티메시 활용.
- 동적 엔티티의 그림자/애니메이션 품질을 거리별 조절.
- 월드 스트리밍과 렌더링 visibility를 동일 개념으로 혼동하지 않는다.
- 프로파일러 측정 전 성능 향상을 단정하지 않는다.

## 10. 멀티플레이 기술

- Godot high-level multiplayer API를 초기 Godot 전용 서버/클라이언트 구간에 사용 가능.
- ENet 기반 peer 연결은 초기 후보.
- `MultiplayerSpawner`/`MultiplayerSynchronizer`는 필요한 엔티티에 선택적으로 사용한다.
- 게임플레이 권한 검증과 상태 변경은 별도 서버 서비스가 담당한다.
- Godot high-level multiplayer 프로토콜을 타 엔진/외부 서버와 직접 호환되는 일반 표준으로 가정하지 않는다.

## 11. 서버 빌드

- headless/dedicated server export를 구성한다.
- 그래픽/오디오 프레젠테이션 코드를 서버에서 실행하지 않도록 역할 분리한다.
- 서버에서 필요한 물리/내비게이션/AI/저장 기능은 유지한다.
- 클라이언트가 서버 역할을 수행할 수 있다는 전제에 의존하지 않는다.

## 12. 오류/로그

로그 레벨: DEBUG, INFO, WARNING, ERROR, FATAL. 로그는 시간, world_id, peer_id, entity_id, request_id, subsystem을 포함할 수 있어야 한다. 민감한 인증 정보는 기록하지 않는다.

## 13. 수용 기준

- 동일 코드베이스에서 클라이언트와 headless 서버 빌드를 만들 수 있다.
- 서버에서 UI/카메라/오디오 의존 없이 세계 시뮬레이션이 실행된다.
- 핵심 게임 규칙이 씬 노드 외부에서 테스트 가능하다.
- 모든 서비스의 권한과 수명 주기가 문서화되어 있다.

## 14. Phase 0~2 구현 현황 (2026-11-15)

이 절은 현재 구현을 기록한다. 위 명세와 충돌하면 위 명세가 기준이다. 임시 가정은 `docs/15` §4(PROVISIONAL)를 참조한다.

### 14.1 실행 경로

| 용도 | 명령 |
|---|---|
| 전체 로컬 검사(테스트 + 스모크) | `tools/check.sh` |
| 테스트만 | `tools/run_tests.sh [--filter=<부분문자열>] [--tier=p0\|p1\|all] [--files=<a>,<b>] [--list]` (docs/12 §9) |
| 바뀐 파일에 맞는 테스트만 | `tools/test_changed.sh [<기준 커밋>] [--dry-run] [--list] [--no-smoke]` (docs/12 §9.2) |
| 전투 봇만 | `tools/combat_bot.sh [<scene_id>[,<scene_id>]]` (docs/12 §9.3) |
| 서버/클라이언트 스모크 | `tools/smoke_test.sh` (`SMOKE_FRAMES`로 프레임 수 조정) |
| headless 전용 서버 | `tools/run_server.sh [--log-level=DEBUG] [--run-frames=N]` |
| 클라이언트(창, 디스플레이 필요) | `tools/run_client.sh` |

Godot 바이너리 경로는 환경 변수 `GODOT`로 지정한다(기본값은 개발 환경 경로). 스크립트는 4.7.2.stable이 아니면 실패한다.

게임 인자(`--` 뒤): `--server`, `--client`, `--log-level=<LEVEL>`, `--world-id=<id>`, `--run-frames=<N>`(N 프레임 후 정상 종료, 0=무한), `--run-seconds=<S>`, `--port=<N>`, `--connect=<host[:port]>`(클라이언트, `--player-key=` 필수), `--player-key=<key>`, `--save-root=user://...`(서버), `--character-name=<이름>`(클라이언트, P2-T9: 생성 화면 없이 그 이름과 기본 외형으로 캐릭터를 만든다. 1~64자, 이름 규칙은 서버가 검사한다, §14.24). 알 수 없는 인자는 오류(종료 코드 2).

예: `tools/run_server.sh --port=24680` 후 `godot --path . -- --client --connect=127.0.0.1:24680 --player-key=alice`.

### 14.2 서비스/노드 수명 주기와 권한

| 구성 요소 | 파일 | 수명 주기 | 실행 역할 |
|---|---|---|---|
| `Main` | `scenes/main/main.tscn`, `scripts/core/main.gd` | 프로세스 전체. 인자 파싱, 설정 로드, 로그 레벨 적용, 종료 코드 관리. | 공통 |
| `GameBootstrap` | `scripts/core/game_bootstrap.gd` | `Main`이 생성, `start()` 1회 호출(2회째는 `ERR_ALREADY_IN_USE`). 세션 동안 유지. | 공통 |
| `GameWorld` | `scenes/world/game_world.tscn`, `scripts/services/world/game_world.gd` | `GameBootstrap`이 `setup(world_id)` 후 트리에 추가. 현재 빈 월드(셀 0개). | 공통(서버 권한 상태는 아직 없음) |
| `ClientView` | `scenes/main/client_view.tscn`, `scripts/presentation/client_view.gd` | 클라이언트 역할에서만 지연 로드. 카메라/조명/환경/버전 라벨. | 클라이언트 전용 |
| `GameLogger`, `BuildInfo`, `LaunchConfig`, `AppSettings`, `GameplaySettings` | `scripts/core/` | 정적 유틸리티/Resource. Autoload 없음. | 공통 |
| `NetworkService` | `scripts/services/multiplayer/network_service.gd` | `GameBootstrap/NetworkService` 경로(모든 프로세스 동일, RPC 경로 일치). 서버: 항상 생성·listen. 클라이언트: `--connect`가 있을 때만. `_exit_tree`에서 서버는 저장 후 종료. | 서버: 검증/복제, 클라이언트: 의도 전송/미러 |
| `ServerWorld` | `scripts/services/world/server_world.gd` | 서버 시작 시 `WorldPersistence.load_or_create`가 생성/복구. 세션 동안 유지. 노드 없음. | 서버 전용(권한 상태: ID, 레지스트리, 인벤토리, 플레이어) |
| `InventoryService`, `EntityRegistry`, `EntityIdGenerator` | `scripts/domain/inventory/`, `scripts/domain/entity/` | `ServerWorld`가 소유. | 서버 전용 |
| `WorldPersistence`, `SaveService`, `SaveMigrator` | `scripts/services/save/` | 서버 부트스트랩이 생성해 `NetworkService`에 주입. | 서버 전용 |
| `ClientWorldState` | `scripts/services/multiplayer/client_world_state.gd` | 클라이언트 `NetworkService`가 소유. 서버가 보낸 상태의 미러(권한 없음). | 클라이언트 |

### 14.4 네트워크 메시지 (Phase 1)

| 방향 | RPC | 채널/모드 | 검증(서버) |
|---|---|---|---|
| C→S | `_rpc_request_join(protocol, game_version, player_key)` | 0 reliable | 타입, 프로토콜 일치, 키 형식/길이, 인원, 중복 키, 핸드셰이크 시간 |
| S→C | `_rpc_join_accepted(player_id, snapshot)` / `_rpc_join_rejected(reason)` | 0 reliable | — (클라이언트는 서버 발신만 수용) |
| S→C | `_rpc_player_joined` / `_rpc_player_left` | 0 reliable | — |
| C→S | `_rpc_move_intent(sequence, direction: Vector2, yaw)` | 1 unreliable_ordered | 타입, 유한값, \|direction\| ≤ 1, \|yaw\| ≤ 2π, 순번 증가, 빈도 제한, 접속 상태 |
| S→C | `_rpc_position_snapshot(tick, rows)` | 1 unreliable_ordered | — (오래된 tick 폐기) |
| C→S | `_rpc_request_pickup(request_id, item_instance_id)` | 0 reliable | 타입, ID 길이, 빈도 제한, 서버 위치 기준 거리, 아이템 위치 상태, 슬롯 |
| S→C | `_rpc_pickup_result`, `_rpc_inventory_item`(소유자), `_rpc_world_item_removed`(전체) | 0 reliable | — |

초기 상태는 `_rpc_join_accepted` 스냅샷(접속 중 플레이어, 월드 아이템, 본인 인벤토리)으로 전달하고, 이후 변경은 같은 reliable 채널로 보내 순서를 보장한다. 클라이언트는 위치/수량/결과를 보내지 않는다. P2-T9부터 캐릭터가 없는 접속자(§14.24)는 접속 스냅샷의 플레이어 목록과 위치 스냅샷에 없고, 그 플레이어의 `_rpc_player_joined`는 접속 때가 아니라 첫 캐릭터가 만들어질 때 나가며(본인 peer에게도 보낸다), 캐릭터 없이 나가면 `_rpc_player_left`를 보내지 않는다. 이동·줍기 의도는 `not_online`으로 거부된다.

### 14.3 테스트

- `tests/run_tests.gd`: `tests/{unit,integration,scenarios}/**/*_test.gd`의 `test_*` 메서드를 실행. 단언이 없는 테스트는 실패 처리.
- 네트워크 테스트: `tests/framework/net_test_cluster.gd`가 한 프로세스 안에서 서버 1 + 클라이언트 N을 각자 `SceneMultiplayer` 서브트리로 띄워 실제 ENet(localhost)으로 통신한다. `tools/smoke_test.sh`는 별도로 서버 1 + 클라이언트 2 **프로세스** 접속을 검사한다.
- Phase 1 수용 시나리오: `tests/scenarios/phase1_acceptance_test.gd`.
- Phase 2 수용 시나리오(P2-Z): `tests/scenarios/phase2_acceptance_test.gd`. 서버 1 + 클라이언트 2(실제 ENet)가 기본 조립 그대로(이동·공격 의도 RPC, 좀비 AI, 발소리, 생존 규칙, NetModule 3개) 같은 좀비와 교전한다. 서버 쪽 직접 호출은 좀비 배치에만 쓴다. 수용 항목과 단언의 대응은 docs/12 §6, 조정한 설정값과 검증하지 못한 항목은 docs/15 §6.13.
- GDScript 런타임 오류는 함수만 중단되고 예외가 없으므로, `tools/run_tests.sh`가 출력에서 `SCRIPT ERROR`/`ERROR:`/`[ERROR]`/`[FATAL]`을 발견하면 실패 처리한다.

### 14.5 Phase 2 확장 지점(P2-0)

Phase 2 기능은 아래 seam으로만 끼워 넣는다. `network_service.gd`는 P2-0 이후 기능 작업에서 수정하지 않는다(동결. 예외는 P2-T9 한 번: 캐릭터 없는 접속자를 알리지 않는 조건과 `announce_player_entered`, §14.24). `server_world.gd`는 Phase 2 동안 B묶음(생존)만 수정한다.

| 구성 요소 | 파일 | 계약 |
|---|---|---|
| `WorldClock` / `WorldClockSettings` | `scripts/core/world_clock.gd`, `world_clock_settings.gd`, `data/tuning/world_clock_settings.tres` | 서버 권한 시계. 달력 시각 `world_time_sec`(실제 초 × `time_scale`, 기본 24)와 행동 시각 `action_time_sec`(실제 초)를 함께 진행한다(§14.16). `step(real_delta, any_online) -> world_delta`, 같은 틱의 증분은 `last_world_delta`/`last_action_delta`. 접속자 0명이면 둘 다 일시정지(설정). world_state `world_time_sec`·`action_time_sec`로 저장 |
| `BucketScheduler` | `scripts/core/bucket_scheduler.gd` | `new(period_sec, bucket_count)`, `add/remove/has/size/bucket_of`, `advance(delta) -> PackedStringArray`. 등록 순서 라운드로빈(결정론), 주기당 각 id 정확히 1회, 한 호출에서 같은 id 중복 없음 |
| `ServerSystem` | `scripts/services/world/server_system.gd` | `get_system_id()`(필수, snake_case), `seed_new_world(world)`, `step(world, action_delta, world_delta)`(매 서버 physics tick. `action_delta` = 실제 초, `world_delta` = 달력 초 = `action_delta` × 배율. 일시정지 중에는 둘 다 0. P2-T1에서 두 번째 매개변수의 뜻을 `real_delta`에서 바꿨다, §14.16), `on_player_online/offline(world, player_id)`, `player_movement_multiplier(player_id)`(기본 1.0, 서버 이동 속도 배율: 모든 시스템 값의 곱을 0~1로 제한), `on_registered(world)`(등록될 때 한 번. 월드를 보관해야 하는 시스템은 약한 참조만, P2-T4), `player_action_block_reason(player_id)`(기본 `""`. 플레이어의 행동(아이템 줍기·내려놓기·사용, 근접 공격)을 막는 사유 코드, 예: `player_dead`(P2-T4, §14.19), `player_resting`(P2-T8, §14.23). 이동은 이 훅이 아니라 `player_movement_multiplier`로 막는다), `to_world_document()`/`restore_world_document(doc)`, `to_player_fragment(player_id)`/`restore_player_fragment(player_id, doc)`. 문서는 JSON-safe + `schema_version`. P2-T9에서 `new_character_block_reason(player_id)`(기본 `""`. 캐릭터가 있는 플레이어가 새 캐릭터를 만들어도 되는지: `character_alive`, `respawn_wait`)와 `on_character_started(world, player_id)`(`start_new_character`가 끝에 부른다)가 추가됐다(§14.24) |
| `ServerWorld` seam | `scripts/services/world/server_world.gd` | `register_system(system) -> Error`, `get_system(id)`, `system_ids()`, `clock`, `step_systems(real_delta) -> world_delta`(시계를 진행하고 각 시스템에 두 증분을 넘긴다). 저장: world_state 스키마 v3(`world_time_sec`, `action_time_sec`), world_state `systems.{id}`, players/<id>.json 스키마 v3(`character_generation`, P2-T4)과 `systems.{id}`. 저장에 없는 시스템은 기본값 유지, 등록되지 않은 시스템 데이터는 경고 후 무시. P2-T4에서 `start_new_character(player_id)`(예전 `respawn_player_at_spawn`을 대체), `player_action_block_reason(player_id)`가 추가됐다(§14.19). P2-T9에서 접속과 월드 진입이 나뉘었다(§14.24): `require_character_creation`, `character_rules`, `create_character(player_id, raw_name, raw_appearance)`, `character_creation_block_reason(player_id)`, `is_player_connected`, `has_character`, `connected_player_ids`, `start_new_character(player_id, profile = null)`. `is_online`·`online_player_ids`는 "캐릭터를 가지고 월드 안에 있는 플레이어"이고 플레이어 파일 스키마는 v5(외형 머리 ID 이전)다 |
| `NetModule` | `scripts/services/multiplayer/net_module.gd` | `NetworkService`의 자식 노드(모든 peer에서 같은 `name`). 훅: `on_server_started(world)`, `on_player_joined/left(peer_id, player_id)`, `server_physics(delta)`, `build_join_fragment(player_id)`(서버), `apply_join_fragment(fragment)`(클라이언트). 자체 `@rpc` 메서드 사용. P2-T9부터 `on_player_joined`는 "플레이어가 월드에 들어왔다"는 뜻이다: 캐릭터가 있는 플레이어는 핸드셰이크 직후, 캐릭터가 없던 접속자는 첫 캐릭터를 만든 순간 불린다(§14.24). `on_player_left`는 모든 접속자의 퇴장에서 불린다 |
| `NetworkService` 공개 헬퍼 | `scripts/services/multiplayer/network_service.gd` | `register_module(module)`(시작 전만), `get_module(name)`, `is_server()`, `is_client()`, `is_from_server()`, `sender_player_id()`, `joined_peers()`, `peer_of_player(id)`, `player_of_peer(peer)`, `can_send_to(peer)`, `reject_intent(peer, intent, reason, player_id)`, `count_rejection(reason)`, `rejected_intent_count(reason)`, `persist(reason)`, `get_world()`, `get_settings()`, `announce_player_entered(player_id)`(P2-T9: 접속해 있던 플레이어가 첫 캐릭터로 월드에 들어왔음을 알린다, §14.24) |
| `ServerComposition` / `CompositionConfig` | `scripts/core/server_composition.gd`, `composition_config.gd` | 시스템/모듈 조립의 유일한 장소. `create_world(world_id, config)`, `install_net_modules(service, config)`. 시스템 사이의 시그널 연결도 여기서 한다(P2-T5: `SurvivalService.player_died` → `ZombieService.on_player_died`, §14.20). `WorldPersistence`, `GameBootstrap`, `NetTestCluster`가 모두 사용 |
| 저장 마이그레이션 | `scripts/services/save/save_migrations.gd` | world_state v1→v2(`world_time_sec`, `systems` 추가), v2→v3(`action_time_sec` 추가, 값은 `world_time_sec`. P2-T1), player v1→v2(`systems` 추가), player v2→v3(`character_generation` 추가, 값은 1. P2-T4), player v3→v4(`character` 추가, 값은 기본 이름과 빈 외형. P2-T9, §14.24). `SaveService` 기본 마이그레이터 |

채널: 0 reliable ordered, 1 unreliable ordered(플레이어 이동), 2 unreliable ordered(AI 엔티티 스냅샷, A묶음 예약). `PROTOCOL_VERSION` = 15(P2-0에서 2, N1 묶음 ZombieNet·SurvivalNet·CombatNet 병합 때 3, P2-T2 InventoryNet에서 4(§14.17), P2-T3 소비 의도에서 5(§14.18), P2-T6~T8 묶음에서 6: 휴식 의도 RPC와 생존 스냅샷 형식 3(§14.23), P2-T9에서 7: `CharacterNet` 모듈(캐릭터 생성 의도, 캐릭터 행, 생성 가능 상태)과 캐릭터 없는 접속자(§14.24), P2-T10~T12 묶음에서 8: 기상 원인(§14.25), `PostureNet` 모듈(§14.26), 다른 플레이어 치료(§14.27), P2-T14에서 9: 건네기 의도와 건네기 알림(§14.28), P2-T15에서 10: 건네기 RPC 삭제와 내려놓기 수량(§14.29), P2-T16에서 11: `TradeNet` 모듈(§14.30), P3-4a에서 12: `StructureNet` 모듈(§15.4), P3-2에서 13: 셀 기반 복제 범위(§15.2), P3-5에서 14: 건축 의도 셋·작업 변화 메시지·구조물 행 11값·접속 조각 스키마 2(§15.5), P3-3에서 15: `ContainerNet` 모듈(§15.3)). 버전별 메시지 목록은 `scripts/core/build_info.gd`의 주석에 있다.

P2-T11에서 `ServerSystem`에 훅 넷이 추가됐다(모두 기본값은 "영향 없음"이고 `ServerWorld`의 같은 이름 함수가 모든 시스템의 값을 모은다, §14.26): `player_attack_block_reason(player_id)`(공격만 막는 사유. `ServerWorld.player_attack_block_reason`은 행동 전체를 막는 사유를 먼저 본다), `player_visibility_multiplier(player_id)`(좀비 시야 거리에 곱하는 가시성, 곱을 0~1로 제한), `player_footstep_loudness_multiplier(player_id)`·`player_footstep_stride_multiplier(player_id)`(발소리 세기·보폭 배율, 곱). 잘못된 값(NaN·무한·음수)은 오류 로그를 남기고 무시한다(1.0으로 취급: 고장 난 시스템이 누구도 숨기지 못한다). 조립에 시그널 연결 둘이 늘었다: `SurvivalService.rest_changed`·`player_died` → `PostureService.on_rest_changed`·`on_player_died`.

P2-T14에서 `ServerSystem`에 훅 하나가 추가됐다(§14.28): `player_is_dead(player_id)`(기본 false. 그 플레이어의 현재 캐릭터가 죽었는지. `ServerWorld.is_player_dead`는 어느 한 시스템이라도 true면 true다). 행동을 **받는** 쪽의 생사를 묻는 훅이다: `player_action_block_reason`은 자는 플레이어도 막으므로 "죽었는가"만 따로 물을 수 없다. `SurvivalService`가 죽은 캐릭터에 대해 true를 돌려준다. `ServerWorld`에는 `try_hand_over_item`이 추가됐다.

### 14.6 생존 계약(B1, system id `survival`)

`scripts/domain/survival/`: `BodyPart`(10부위, 저장 이름), `Wound`(bruise/laceration/fracture/burn/bite/scratch, severity 0~1), `DamageInput`(서버가 만든 피해: source_id, body_part, wound_type, amount), `InfectionState`(단계 none~zombified, 노출 bite/scratch/blood), `PlayerVitals`(players/<id>.json `systems.survival`), `SurvivalSettings`(`data/tuning/survival_settings.tres`), `SurvivalService`(ServerSystem).

다른 시스템은 `world.get_system(SurvivalService.SYSTEM_ID) as SurvivalService`로 얻어 아래만 호출한다(반환된 PlayerVitals는 읽기 전용): `is_alive`, `try_spend_stamina`, `handling_multiplier`, `movement_speed_multiplier`, `apply_damage(player_id, DamageInput) -> ActionResult`, `stop_bleeding(player_id, wound_id) -> ActionResult`, `apply_infection_exposure(player_id, InfectionState.Exposure, source_id) -> ActionResult`, `apply_infection_treatment(player_id, source_id) -> ActionResult`, `infection_stage(player_id) -> InfectionState.Stage`, `has_player`, `get_vitals`. 이벤트 형식과 실패 사유 코드는 `survival_service.gd` 상단 주석이 기준이다. B2에서 `need_category(player_id, NeedKind.Kind)`, `worst_need_category(player_id)`가 추가됐다(`NeedKind`: 허기/갈증/피로와 양호/주의/위험 범주).

B3에서 `Wound.is_bleeding`과 `PlayerVitals.died_at_world_time`을 저장 상태로 추가하고 생존 fragment 스키마를 v2로 올렸다(v1은 새 필드 기본값으로 읽음). `step`은 접속 중인 플레이어에게만 월드 시간을 적용한다. 생존 중에는 욕구 증가, 출혈 피해, 허기/갈증 최대치 피해, 조건부 체력·상처 회복을 처리하고, 사망 중에는 욕구/피해/회복을 멈춘 채 리스폰 시각만 판정한다. 모든 욕구가 `GOOD`이고 출혈이 없을 때만 체력과 상처 severity가 회복되며 severity 0 상처는 제거된다. 체력 0은 사망 시각을 남기고 `player_died`를 로그에 기록하며(`apply_damage` 결과는 B1 계약대로 `player_wounded` + `died: true`) 설정 지연 뒤 `ServerWorld.respawn_player_at_spawn`으로 설정 스폰 위치를 복원하면서 이전 이동 입력을 제거한다. 인벤토리/RNG는 유지하고 vitals·욕구·상처·감염은 설정값으로 초기화한다. 연속 구간을 욕구 임계·사망·리스폰 경계에서 적분하므로 틱 크기와 무관하다(허용 오차 1e-3). B3 임시 수치는 docs/15 P2-13~P2-17에 기록한다.

B4에서 `InfectionState.stage_elapsed_world_sec`를 추가하고 생존 fragment 스키마를 v3으로 올렸다(v1/v2는 경과 시간 0으로 읽음). 서버는 접속 중이고 생존한 플레이어의 활성 월드 시간만 누적해 `LATENT → EARLY → PROGRESSING → SEVERE → TERMINAL → ZOMBIFIED`를 진행한다. 각 단계 시간과 감염 경로별 시간 배율은 `SurvivalSettings`에서 읽으며 감염 단계 경계를 B3의 구간 적분 경계에 포함한다. `ZOMBIFIED` 진입 즉시 원인 `infection`으로 사망시키고 플레이어 좀비는 만들지 않으며, 기존 리스폰이 감염을 해제한다(P2-T5부터는 감염으로 죽은 자리에 좀비가 생긴다, §14.20. 새 캐릭터는 감염 없이 시작한다, §14.19). 단계 변화는 `player_infection_stage_changed` 로그(`player_id`, `from`, `to`, `world_time`)로 남긴다.

단계별 스태미나 회복 배율은 기존 욕구 배율과 곱하고, 단계별 체력 감소율은 출혈·굶주림·탈수 피해와 합산한다. 양수인 감염 체력 감소가 적용되는 동안에는 자연 회복을 허용하지 않는다. 치료 seam `apply_infection_treatment(player_id, source_id)`는 설정된 최대 단계 이하에서 감염을 해제하고 `player_infection_cured`를 반환·기록하며, 아이템·품질·의료 능력 판정은 후속 티켓 소유다. 읽기 전용 `infection_stage(player_id)`는 현재 단계를 반환한다. 임시 수치는 docs/15 P2-7/P2-8/P2-18/P2-19에 기록한다. 감염 복제는 §14.14(P2-N1c), 섭취는 §14.18(P2-T3: `reduce_needs`, `check_reduce_needs`), 붕대는 §14.21(P2-T6: `bleeding_wound_ids`, `check_stop_worst_bleeding`, `stop_worst_bleeding`. 지혈 seam `stop_bleeding`이 아이템과 연결됐다), 치료제는 §14.22(P2-T7: `check_infection_treatment`. 치료 seam `apply_infection_treatment`이 아이템과 연결됐다. 품질·의료 능력 판정은 여전히 없다), 수면(휴식)은 §14.23(P2-T8: `is_resting`, `start_rest`, `stop_rest`. 쉬는 동안 피로가 줄고, 이 절의 "욕구 증가"는 쉬는 플레이어의 피로에는 적용되지 않는다)에서 추가됐다.

P2-T1부터 이 절의 "월드 시간"은 달력 시간이고, 스태미나 회복·리스폰 대기·피해 이벤트 묶는 간격만 행동 시간(실제 초)이다. 설정 이름은 `stamina_regen_per_sec`, `respawn_delay_sec`, `survival_damage_event_interval_sec`로 바뀌었고 생존 fragment 스키마 v4가 `died_at_action_time`을 추가했다. 구간 적분이 두 축을 함께 다루는 방식은 §14.16.

P2-T4부터 위 B3·B4의 "리스폰"은 **영구 사망 뒤 새 캐릭터 시작**이다(§14.19가 우선): 사망 순간 소지품이 전부 죽은 자리에 놓이고, 대기 시간 뒤 스폰 지점에서 빈 인벤토리·다음 세대 번호로 시작한다. "인벤토리 유지"와 `ServerWorld.respawn_player_at_spawn`은 더 이상 없다(`start_new_character`). 대기 시간·초기 욕구 설정(`respawn_delay_sec`, `respawn_hunger` 등)과 이벤트 이름 `player_respawned`는 그대로 쓴다. 죽은 캐릭터는 아이템을 줍거나 내려놓을 수 없다(`player_action_block_reason`).

P2-T9부터 전용 서버에서는 새 캐릭터가 저절로 시작하지 않는다(§14.24가 우선): 대기 시간이 지난 뒤 플레이어가 이름과 외형을 정해 새 캐릭터를 만들어야 시작하고, 그때까지 죽은 상태가 유지된다. 생존 상태 초기화는 `ServerSystem.on_character_started` 훅으로 옮겨져 자동 시작과 요청에 의한 시작이 같은 코드를 지난다. 접속했지만 캐릭터가 없는 플레이어는 생존 상태 자체가 없다(`has_player`가 false).

P2-T10부터(§14.25가 우선) `handling_multiplier`는 팔·손 상처 배율에 **피로 범주의 배율**을 곱한 값이다(작업 능력: 근접 피해에 쓰이고, 이후의 제작·건축도 이 값을 써야 한다). `rest_danger(player_id)`가 추가됐고, 자는 플레이어에 대한 `apply_damage`는 체력을 설정 하한 아래로 내리지 않는다(이벤트 계약 `player_wounded` + `died`는 그대로이고 그 경우 `died`가 false다).

테스트 더블: `tests/framework/test_counter_system.gd`, `tests/framework/test_echo_module.gd`(배포 코드 아님). `NetTestCluster.extra_module_factories`로 테스트 전용 모듈을 추가할 수 있다.

### 14.7 P1-4 클라이언트 카메라/입력

- `ClientView`는 클라이언트 역할에서만 생성되며 `GameBootstrap.get_network()`의 `ClientWorldState`를 구독한다. 서버 headless 경로는 해당 신/스크립트/설정을 로드하지 않는다.
- `CameraOrbitMath`, `InputIntentMath`, `MoveIntentSender`는 노드 없는 `RefCounted`로 카메라 각도/위치, 카메라 기준 월드 XZ 방향, 입력 데드존/정규화, 전송 주기를 계산한다.
- 이동 RPC는 입력 변경 시 즉시, 유지 시 0.2초 주기, 정지 시 `Vector2.ZERO` 1회만 전송한다. 클라이언트가 전송하는 값은 월드 XZ 방향과 yaw뿐이며 위치·속도·시간은 전송하지 않는다.
- 입력 액션은 `ClientInputActions`가 코드로 등록하며, 기존 액션은 덮어쓰거나 바인딩을 중복 추가하지 않는다. 키·데드존·전송 기준은 `data/tuning/camera_settings.tres`에 있다.
- 플레이어는 `ClientWorldState.players`의 서버 위치에 캡슐로 표시하고 로컬/원격 색을 구분한다. 줍기는 로컬 위치에서 가장 가까운 미러 아이템 ID만 `request_pickup`으로 보내고 거리/획득 판정은 서버에 남겨 둔다.

### 14.8 소음 계약(P2-A1, system id `noise`)

`scripts/domain/noise/`: `NoiseEvent`(docs/02 §5.3 필드: `source_id`, `position`, `loudness`, `frequency_profile`, `event_time`, `occlusion_context` + 실행 중 전용 `noise_id`/`sequence`), `NoisePerception`(조회 결과 한 줄: `event`, `intensity`, `distance`), `NoiseOcclusion`(차폐 인터페이스, 기본은 차폐 없음), `NoiseSettings`(`data/tuning/noise_settings.tres`), `NoiseService`(ServerSystem). 네트워크 코드는 없다. 생존 다음, 좀비 앞에 등록한다.

다른 시스템은 `world.get_system(NoiseService.SYSTEM_ID) as NoiseService`로 얻어 아래를 호출한다.

| API | 계약 |
|---|---|
| `emit(source_id, position, loudness, frequency_profile, occlusion_context = {}) -> ActionResult` | 성공 이벤트 `{event_type: "noise_emitted", noise_id, source_id, position: [x, y, z], loudness, frequency_profile, event_time}`. 실패 사유: `bad_noise_source`(빈 ID), `bad_noise_position`(NaN/무한), `noise_out_of_world`(월드 경계 밖), `bad_noise_loudness`(NaN/무한/0 이하), `noise_loudness_too_high`(상한 초과), `bad_noise_profile`, `bad_noise_occlusion_context`(JSON-safe 아님). 실패하면 상태가 바뀌지 않는다 |
| `query_audible(position, hearing_multiplier, since_time) -> Array[NoisePerception]` | 지금 그 위치에서 들리는 소음을 센 순서(같으면 발생 순서)로 돌려준다. `event_time > since_time`인 것만 포함(둘 다 행동 시각, §14.16)(`NoiseService.SINCE_ALWAYS` = 전부). 잘못된 입력(NaN, 경계 밖, 배율 0 이하)은 빈 목록. 반환된 `event`는 읽기 전용 |
| `max_audible_distance(loudness, hearing_multiplier) -> float` | 방금 난 소리가 들리는 최대 거리(음수 = 들리지 않음) |
| `purge_expired() -> int`, `active_count()`, `get_event(noise_id)`, `set_occlusion(provider)` | 만료 정리(평소에는 `step`이 호출), 진단, 차폐 구현 교체 |

- 세기 모델과 수치는 docs/15 P2-20. 시간 감쇠·만료는 행동 시간(실제 초, §14.16) 기준이라 달력 배율과 무관하고, 월드 시계가 멈춘 동안(접속자 0명)에는 줄지도 사라지지도 않는다. 만료된 소음은 정리 전이라도 조회에 나오지 않는다.
- 공간 조회: 소음은 XZ 평면 해시 격자(기본 16m)의 한 칸에 들어간다. 조회는 듣는 쪽 칸에서 "지금 가장 큰 소음이 들릴 수 있는 거리"만큼의 이웃 칸만 훑고, 그 후보 목록을 (칸, 범위)별로 캐시한다. 같은 칸에 있는 다른 청취자는 소음이 추가·삭제되기 전까지 캐시를 다시 쓴다(무리 지은 좀비 N마리가 칸 훑기 1번을 공유, docs/02 §6.3). 점유 칸 수가 이웃 칸 수보다 적으면 점유 칸만 훑는다. `query_audible_brute_force`는 격자 없이 전부 검사하는 기준 구현이며 테스트가 두 결과가 같은지 비교한다.
- 저장하지 않는다(`to_world_document()`는 빈 문서). 이유와 ID 형식은 docs/15 P2-23. 다른 시스템이 저장 문서에 `noise_id`를 넣으면 안 되고, 필요하면 위치·시간을 복사해 저장한다.
- 소음을 내는 호출자: 근접 공격(`CombatService`, §14.10)이 휘두를 때마다, 플레이어 이동(`PlayerNoiseService`, §14.11)이 보폭마다 `emit`을 호출한다.

### 14.9 좀비 계약(P2-A2, system id `zombie`)

`scripts/domain/zombie/`: `ZombieState`(좀비 한 마리의 저장 가능한 상태), `ZombiePerception`(노드 없는 시야·방향 규칙), `ZombieSettings`(`data/tuning/zombie_settings.tres`), `ZombieService`(ServerSystem). 네트워크 코드는 없다. 등록 순서는 `survival` → `noise` → `zombie`이며 좀비는 앞의 둘을 `world.get_system`으로 얻어 쓴다. 임시 가정은 docs/15 P2-24~P2-32.

상태(`ZombieState.STATE_NAMES`, docs/02 §6.1): `idle`(대기/배회), `investigate`(소리 조사·피격 방향 확인), `chase`(한 번 발견한 대상 추격), `attack`(사거리 안), `search`(대상 상실 후 수색), `dormant`(필드만), `dead`(시체, 일정 시간 뒤 제거), `rising`(사람이었던 좀비가 일어나는 중, zombie-rise). `rising`은 `ZombieSettings.rise_duration_sec`(docs/15 ZR-02) 동안 이동·회전·감지·대상 선택·공격을 하지 않고, 피해는 평소처럼 받으며 맞아도 줄지 않는다. 시간이 되면 `idle`(cause `risen`)이 되고, 그동안 맞았으면 그 뒤 첫 판단에서 때린 쪽에 반응한다. 남은 시간은 기존 필드 `state_until`(행동 시간)에 저장된다. 흐름: idle → (소음) investigate → (도착/시간 초과) search → (시간 초과) idle, 어느 상태든 대상을 처음 보면 chase → 사거리 안이고 선이 열리면 attack이다. 이미 추격 중인 대상은 보이지 않아도 현재 서버 위치를 계속 쫓고, 30m를 넘게 멀어지거나 유효한 대상이 아니게 되면 마지막 추적 위치를 search한다(ADR-028).

주기: 이동 적분은 살아 있는 모든 좀비에 대해 매 서버 틱, AI 판단(감지·상태 전환·공격)은 좀비마다 `ai_period_sec`에 한 번 `BucketScheduler`로 분산하고 한 틱에 `max_ai_updates_per_tick`개까지만 처리한다(나머지는 대기열에서 다음 틱으로). 피격된 좀비는 대기열 맨 앞에 들어간다. 모든 시간·속도는 행동 시간(실제 초, §14.16)이라 달력 배율과 무관하고, 시계가 멈추면 아무 일도 일어나지 않는다. 행동 시각은 틱 길이를 더해 만든 값이므로 공격 가능 시각(선딜·쿨다운)은 `ZombieService.TIME_EPSILON_SEC`(1e-6초)만큼의 허용 오차로 비교한다: 쿨다운이 판단 주기의 정수배면 실제 공격 간격이 쿨다운과 같다(P2-Z에서 고친 결함, docs/15 §6.13). yaw는 플레이어와 같은 규약(0 = −Z, 전방 = (−sin, 0, −cos), `Node3D.rotation.y`)이다.

| API | 계약 |
|---|---|
| `rise_elapsed_sec(zombie_id) -> float` | 네트워크용 읽기 전용. `rising`인 좀비가 일어난 지 몇 초인지, 아니면 `NOT_RISING`(-1) |
| `spawn_zombie(world, position, yaw = 0.0, look = {}, rising = false) -> ActionResult` | `rising`은 사람이었던 좀비만 참이다(플레이어 §14.20, `NpcHealth`). `EntityIdGenerator`로 `zombie_<순번>` 발급, `EntityRegistry`에 kind `zombie`로 등록. 위치는 월드 경계로 clamp. 실패: `bad_zombie_position`(NaN/무한), `zombie_limit`(상한), `zombie_id_failed` |
| `apply_damage_to_zombie(zombie_id, amount, source_id) -> ActionResult` | 근접 전투(C1)가 호출. 성공 이벤트 `{event_type: "zombie_damaged", zombie_id, source_id, damage, health_after, died, world_time}`. 체력 0이면 `dead`. 살아 있으면 다음 판단에서 `source_id`(접속 중인 생존 플레이어일 때)를 향해 돌아보고, 보이면 추격, 안 보이면 그 위치를 조사한다. 실패: `unknown_zombie`, `zombie_dead`, `bad_damage_amount`(NaN/무한/0 이하), `bad_damage_source`(빈 ID) |
| `snapshot_rows() -> Array[Dictionary]` | 네트워크용 읽기 전용. 스폰 순서로 `{id: String, position: Vector3, yaw: float, state: String, health_fraction: float(0~1)}`. 시체는 제거 전까지 `state: "dead"`로 포함 |
| `drain_events() -> Array[Dictionary]` | 네트워크용 읽기 전용. 지난 호출 이후 쌓인 이벤트를 오래된 순으로 돌려주고 비운다(최대 `max_pending_events`개 보관) |
| `has_zombie`, `get_zombie(id) -> ZombieState`(읽기 전용), `zombie_ids()`, `zombie_count()`, `living_count()` | 조회 |
| `on_player_died(world, player_id, cause, infection_stage)` | `SurvivalService.player_died` 시그널의 수신부(P2-T5, §14.20). 설정된 규칙에 맞는 사망이면 `player_rise_delay_sec` 뒤 그 플레이어가 죽은 위치·방향에 좀비 하나를 `spawn_zombie`로 만든다. 상한이면 생략하고 경고 로그와 `skipped_player_zombie_count`를 남긴다 |

이벤트(모두 `event_type`, `zombie_id`, `world_time` 포함, 위치는 `[x, y, z]`, JSON-safe. `world_time`은 달력 시각이다, §14.16):

| event_type | 추가 필드 |
|---|---|
| `zombie_spawned` | `position`, `yaw` |
| `zombie_detected` | `sense`(`sight`/`sound`/`damage`), `target_id`(시각·피격은 플레이어 ID, 소리는 소음의 `source_id`), `position` |
| `zombie_state_changed` | `from`, `to`, `cause`(`sight`, `in_range`, `attacked`, `noise`, `target_lost`, `investigated`, `search_timeout`, `risen`), `target_id` |
| `zombie_attacked` | `target_id`, `wound_type`(`bite`/`scratch`), `body_part`, `damage`, `target_health_after`, `target_died`, `infection`(`player_infected`/`infection_exposure_resisted`/실패 사유) |
| `zombie_hit_structure` | `structure_id`, `destroyed`(이 한 번으로 부서졌나). f12-break-repair, §15.4.2 |
| `zombie_damaged` | `source_id`, `damage`, `health_after`, `died` |
| `zombie_died` | `source_id` |
| `zombie_removed` | — |

- 시야와 가시성(P2-T11, §14.26·ADR-028이 우선): 좀비가 플레이어를 **처음 발견하는** 거리는 `sight_range_m × light_sight_multiplier × 그 플레이어의 가시성`이다. 가시성은 `ServerWorld.player_visibility_multiplier(player_id)`로 묻는 0~1의 값이고(자세와 움직임에서 나온다: 서서 움직임 1.0, 서서 정지 0.8, 누워 잠 0.6, 엎드려 이동 0.4, 엎드려 정지 0.2), 좀비 시스템은 자세·수면·이동을 알지 못한다. 시야각과 구조물 선 차단도 처음 발견에는 그대로 적용된다. 추격·공격 중이고 직전 판단에서 보였던 대상의 가시성은 `tracked_target_min_visibility`(기본 1.0)보다 낮아지지 않지만, 추격 유지 자체는 가시성이나 시야에 의존하지 않는다.
- 추격 상실(ADR-028): 유효한 현재 대상과의 XZ 거리가 `pursuit_break_distance_m`(기본 30m) 이하이면 `target_visible`이 false여도 대상의 현재 **서버 위치**를 이동 목표와 `focus_position`으로 갱신한다. 벽·닫힌 문은 기존 `NavigationService`로 돌아가고, 길이 없으면 앞에서 멈춘다. 거리가 30m를 넘으면 대상 ID를 지우고 마지막으로 갱신한 `focus_position`을 `search_duration_sec`(기본 12초) 동안 수색한다. 대상 사망·접속 해제와 시각/피격/소리 우선순위에 따른 다른 목표 선택은 기존 규칙 그대로다.
- 공격: 좀비는 플레이어 체력을 직접 바꾸지 않는다. 서버가 `DamageInput`(source = 좀비 ID, 부위·상처 종류·피해량은 설정과 좀비 RNG)을 만들어 `SurvivalService.apply_damage`에 넘기고, 이어서 `apply_infection_exposure`(물림 = BITE, 긁힘 = SCRATCH)를 호출한다. 대상은 접속 중이고 살아 있는 플레이어뿐이다.
- 결정론: 좀비마다 RNG(seed = hash("<rng_seed>:<zombie_id>"))를 갖고 배회·수색 지점·공격 굴림에 쓴다. 같은 seed와 같은 입력이면 좀비 문서·이벤트·플레이어 피해가 같다(테스트로 확인).
- 저장: world_state.json `systems.zombie` = `{schema_version: 1, rng_seed, rng_state, zombies: [ZombieState.to_dict()]}`(64비트 RNG 값은 문자열). 불러올 때 ID 형식·중복·tombstone·수치 범위를 검사하고 하나라도 틀리면 월드 복구를 실패시킨다. `seed_new_world`는 새 월드에만 개발용 좀비를 놓는다. 저장하지 않는 것은 docs/15 P2-31.
- 테스트: `tests/unit/zombie_perception_test.gd`, `tests/unit/zombie_service_test.gd`(고정 seed 시나리오, 시야/소리 구분, 30m 경계·초과 뒤 12초 수색 복귀, 사망·오프라인 대상 제외, 추격 상태 저장→재생성→로드와 결정론, 2초 틱으로 3시간 soak, 잘못된 입력), `tests/unit/zombie_navigation_test.gd`(처음에는 벽 뒤 대상을 못 보지만 이미 추격한 30m 안 대상은 벽을 돌아 도달).

### 14.10 근접 전투 계약(P2-C1, system id `combat`)

`scripts/domain/combat/`: `MeleeWeaponDefinition`(무기 한 종류의 정적 정의 Resource), `MeleeWeaponCatalog`(무기 ID·아이템 ID로 찾는 읽기 전용 목록, `resources/definitions/melee_weapons/*.tres`를 읽음), `MeleeHitRules`(노드 없는 판정 규칙: 호 안 여부, 대상 선택, 피해 계산), `CombatSettings`(`data/tuning/combat_settings.tres`), `CombatService`(ServerSystem). 네트워크 코드는 없다. 등록 순서는 `survival` → `noise` → `player_noise`(§14.11) → `zombie` → `combat`이며 전투는 `survival`·`noise`·`zombie`를 `world.get_system`으로 얻어 쓴다. `CompositionConfig`에 `combat`, `melee_weapons` 필드가 추가됐고 `validate()`가 무기 목록을 아이템 목록·소음 설정과 대조한다. 임시 가정은 docs/15 P2-40~P2-47.

클라이언트가 보낼 수 있는 것은 "누가(`player_id`, 네트워크 계층이 peer에서 구함) 어느 방향으로(`aim_yaw`) 휘둘렀다"뿐이다. 위치·대상·무기·피해·명중 여부·사망은 모두 서버 상태에서 정한다(docs/02 §5.2).

| API | 계약 |
|---|---|
| `request_melee_attack(world, player_id, aim_yaw) -> ActionResult` | N1의 RPC 핸들러가 부르는 진입점. 아래 순서로 검증하고 하나라도 실패하면 아무것도 바뀌지 않는다(스태미나·쿨다운·RNG·소음·이벤트 모두). 성공하면 `melee_attack` 이벤트를 돌려주고 같은 이벤트를 큐에 넣는다 |
| `weapon_for(world, player_id) -> MeleeWeaponDefinition` | 지금 공격하면 쓰일 무기(없는 플레이어는 null). 표시용 조회 |
| `cooldown_remaining(player_id) -> float` | 다음 공격까지 남은 실제 초(행동 시간, 0 = 가능) |
| `drain_events() -> Array[Dictionary]` | 네트워크용 읽기 전용. 지난 호출 이후의 이벤트를 오래된 순으로 돌려주고 비운다. 최대 `max_pending_events`(256)개 보관, 넘으면 오래된 것부터 버리고 `dropped_event_count`를 올린다(좀비 이벤트 큐와 같은 방식) |

검증 순서와 실패 사유 코드(먼저 걸린 것 하나만 반환):

| 사유 | 조건 |
|---|---|
| `combat_unavailable` | `world`가 null이거나 `survival`/`zombie` 시스템이 등록되지 않음(조립 오류) |
| `bad_aim_yaw` | NaN·무한, 또는 `\|aim_yaw\|` > `max_abs_aim_yaw`(기본 2π, 이동 의도의 yaw와 같은 범위) |
| `unknown_player` | 이 월드의 플레이어가 아님(빈 ID, 좀비 ID 포함) |
| `not_online` | 접속 중이 아님 |
| `player_dead` | 사망 상태 |
| `player_resting` | 누워 쉬는 중(P2-T8, §14.23). `ServerWorld.player_action_block_reason`이 돌려주는 사유를 그대로 쓰므로 다른 시스템이 행동을 막는 사유가 생기면 이 자리에서 함께 거부된다 |
| `player_prone` | 엎드린 채로는 공격할 수 없다(P2-T11, §14.26). 전투는 `ServerWorld.player_attack_block_reason`을 묻고, 그 함수가 행동 전체를 막는 사유(위 둘)를 먼저, 공격만 막는 사유를 다음에 돌려준다 |
| `no_weapon` | 쓸 무기 정의가 없음(맨손 정의 누락 = 설정 오류, 시작 시 `validate()`가 먼저 잡는다) |
| `attack_on_cooldown` | 직전 공격의 쿨다운(행동 시간, 실제 초)이 남음 |
| `not_enough_stamina` | 스태미나가 무기 비용보다 적음(`SurvivalService.try_spend_stamina`가 마지막 검사이자 차감) |

승인된 공격의 처리:

- 무기: `CombatSettings.inventory_weapon_rule`에 따라 플레이어 인벤토리의 아이템 중 `MeleeWeaponDefinition.item_definition_id`와 일치하는 것을 찾는다. `HIGHEST_DAMAGE`(기본, 기본 피해가 가장 큰 무기·같으면 무기 ID가 작은 것), `FIRST_SLOT`(슬롯 번호가 가장 작은 무기 아이템), `UNARMED_ONLY`(항상 맨손). 해당 아이템이 없으면 `unarmed_weapon_id`(맨손)이다. 장비 슬롯은 아직 없다.
- 대상: 서버가 가진 플레이어 위치와 `aim_yaw`(플레이어에 저장된 `yaw`는 쓰지도 바꾸지도 않는다)를 기준으로, 무기 사거리(`range_m`) 안이고 조준 방향을 중심으로 한 호(`arc_angle_deg`, 전체 각) 안에 있는 **살아 있는 좀비 중 가장 가까운 1마리**. 거리가 같으면 좀비 ID가 작은 쪽. XZ 평면에서만 계산하며 yaw 규약은 플레이어·좀비와 같다(0 = −Z). 플레이어는 대상이 되지 않는다(PvP 비활성, docs/00).
- 피해: `무기 base_damage × SurvivalService.handling_multiplier(player) × uniform(damage_roll_min, damage_roll_max)`. `handling_multiplier`는 P2-T10부터 팔·손 상처 배율 × 피로 배율이라(§14.25) 피로가 주의·위험이면 전투 코드 변경 없이 근접 피해가 줄어든다. 난수는 전투 RNG(seed = `CombatSettings.rng_seed`, 상태 저장)이고 **대상이 있는 공격에서만** 한 번 뽑는다. 적용은 `ZombieService.apply_damage_to_zombie(target, damage, player_id)`이므로 맞은 좀비는 좀비 계약(§14.9)대로 공격자를 인지한다.
- 빗나가도(대상 없음) 스태미나를 쓰고 쿨다운이 시작되며 소음이 난다. 소음은 `NoiseService.emit(player_id, 플레이어 위치, 무기 noise_loudness, 무기 noise_frequency_profile)`이고 `noise_loudness`가 0이면 내지 않는다.
- 쿨다운은 플레이어별 "다음 공격 가능 행동 시각"으로 기억한다(§14.16). 접속을 끊었다 다시 들어와도 초기화되지 않는다.

이벤트 `melee_attack`(`ActionResult.event`와 `drain_events()`가 같은 형식, JSON-safe):

| 필드 | 내용 |
|---|---|
| `event_type` | `"melee_attack"` |
| `attacker_id` | 공격한 플레이어 ID |
| `weapon_id` | 쓰인 무기 정의 ID(`unarmed` 등) |
| `aim_yaw` | 조준 방향, [−π, π]로 정규화한 값 |
| `position` | 공격 순간 공격자의 서버 위치 `[x, y, z]` |
| `hit` | 대상에게 피해가 들어갔는지 |
| `target_id` | 맞은 좀비 ID, 빗나가면 `""` |
| `damage` | 들어간 피해, 빗나가면 0 |
| `target_health_after` | 맞은 뒤 좀비 체력, 빗나가면 0 |
| `target_died` | 이 공격으로 좀비가 죽었는지 |
| `world_time` | 월드(달력) 시각 |

- 저장: world_state.json `systems.combat` = `{schema_version: 1, rng_seed, rng_state}`(64비트 값은 문자열). 형식이 틀리면 월드 복구를 실패시키고 아무것도 바꾸지 않는다. 쿨다운과 아직 전달하지 않은 이벤트는 저장하지 않는다(이유는 docs/15 P2-44).
- 결정론: 같은 seed와 같은 요청 순서면 이벤트가 같고, 저장→재생성→로드 뒤에도 피해 굴림이 이어진다(테스트로 확인). 전투는 `step`에서 하는 일이 없어 좀비와 달리 저장을 사이에 두어도 결과가 달라지지 않는다.
- 무기 정의 데이터: `unarmed`(맨손), `dev_melee_pipe`(둔기, 아이템 `dev_melee_pipe`가 인벤토리에 있을 때). 개발용 파이프 아이템은 정의만 있고 월드에는 놓지 않았다(docs/15 P2-47).
- 테스트: `tests/unit/combat_rules_test.gd`(순수 규칙·정의·설정 검증), `tests/unit/combat_service_test.gd`(사거리·호, 가장 가까운 대상, 쿨다운, 스태미나, 사망·오프라인·없는 플레이어, 잘못된 aim_yaw, 팔 부상 피해 감소, 연속 공격으로 좀비 사망, 인벤토리 무기 규칙, 공격 소음에 다른 좀비가 조사 상태로, 이벤트 큐 상한, 같은 seed 재현, 저장→로드 후 RNG 이어짐, 손상 문서 거부).

### 14.11 플레이어 이동 소음 계약(P2-A3, system id `player_noise`)

`scripts/domain/player_noise/`: `FootstepRules`(노드 없는 규칙: 걷는 중인지, 순간이동인지, 한 틱의 이동에서 발소리가 나는 지점), `PlayerNoiseSettings`(`data/tuning/player_noise_settings.tres`), `PlayerNoiseService`(ServerSystem). 소음 시스템(`scripts/domain/noise/`)과 소유를 나누려고 별도 디렉터리에 둔다. 네트워크 코드도, 클라이언트 입력도 없다: 유일한 근거는 서버가 플레이어를 얼마나 움직였는지다. `noise` 다음, `zombie` 앞에 등록해 발소리가 난 틱에 좀비가 들을 수 있게 한다. `CompositionConfig`에 `player_noise` 필드가 추가됐고 `validate()`가 세기·주파수 이름을 소음 설정과 대조한다. 임시 가정은 docs/15 P2-48~P2-50.

동작: 매 서버 틱(`NetworkService`가 `step_movement` 다음에 `step_systems`를 부르므로 그 틱의 이동이 반영된 뒤), 접속 중이고 살아 있는 플레이어마다 직전 틱 위치와 지금 위치의 XZ 거리를 그 플레이어의 "마지막 발소리 이후 걸은 거리"에 더한다. `stride_length_m`(2m)를 채울 때마다 `NoiseService.emit(player_id, 경로 위의 지점, footstep_loudness, footstep_frequency_profile)`을 호출한다. 한 틱에 여러 걸음이 나오면(긴 틱) 경로를 따라 나눠 놓으므로 틱 길이와 무관하게 이동 거리에 비례한다. 틱당 플레이어 한 명의 발소리는 `max_footsteps_per_tick`개까지다.

발소리가 나지 않는 경우:

| 경우 | 처리 |
|---|---|
| 정지, 또는 `min_speed_mps`(0.5m/s)보다 느린 이동 | 소음 없음, 걸은 거리에도 더하지 않는다 |
| 사망한 플레이어 | 소음 없음. 걸은 거리 기록을 지우므로 리스폰 뒤에는 새로 센다 |
| 오프라인 플레이어 | 추적하지 않는다(`on_player_offline`에서 기록 삭제). 다시 접속한 뒤 첫 틱의 위치가 기준점이 된다 |
| 월드 시계 정지(`action_delta` = 0) | 소음 없음. 정지 중에 움직인 거리는 나중에도 세지 않는다 |
| 순간이동: `teleport_speed_mps`(15m/s)보다 빠른 위치 변화(리스폰, 관리자 이동 등) | 소음 없음, 걸은 거리를 0으로 되돌린다 |
| `footstep_loudness` = 0, 또는 소음 시스템 미등록 | 전체 비활성 |

자세에 따른 발소리(P2-T11, §14.26): 발소리의 세기와 보폭은 설정값에 `ServerWorld.player_footstep_loudness_multiplier(player_id)`·`player_footstep_stride_multiplier(player_id)`를 곱한 값이다(기본 1.0). 엎드린 플레이어는 세기 ×0.4, 보폭 ×0.5라서 발소리 하나가 들리는 거리가 7m에서 2.2m로 줄어든다(기본 소음 설정). 세기 배율이 0이면 그 플레이어는 소리를 내지 않는다. 이 시스템은 자세를 알지 못한다. "걷는 중인지"의 기준 속도(`min_speed_mps`)는 그대로라 엎드려 기는 속도(1.4m/s)도 발소리를 낸다.

- 속도는 `action_delta`(실제 초)로 계산한다(`ServerWorld.step_movement`가 실제 초 단위로 이동을 적분하기 때문). 소음의 시각·감쇠도 소음 시스템대로 행동 시간이다(§14.8).
- 플레이어를 처음 보는 것은 `step`이다. 그래서 접속 직후부터 첫 틱까지의 위치 변화는 발소리가 되지 않는다(첫 틱의 이동 최대 한 번이 빠진다).
- 한 틱의 발소리는 플레이어 ID 순서로 낸다(결정론). 난수는 쓰지 않는다.
- 저장하지 않는다(`to_world_document()`·`to_player_fragment()` 모두 빈 문서). 상태가 "보폭 하나보다 짧은 걸은 거리"뿐이고, 재시작 뒤에는 모두 오프라인이라 어차피 0에서 시작한다(docs/15 P2-50).
- 진단: `last_footstep_count`(이번 틱), `total_footstep_count`.
- 테스트: `tests/unit/player_noise_test.gd`(순수 규칙, 이동 거리에 비례한 발소리 수와 위치, 긴 틱, 정지·저속·사망·리스폰·오프라인·순간이동·시계 정지 무소음, 소음 만료, 저장 없음, 등 뒤를 걷는 플레이어를 좀비가 소리로 조사하는 통합 시나리오와 발소리를 끈 대조 시나리오).
### 14.12 좀비 네트워크 복제(P2-N1a, NetModule `ZombieNet`)

서버의 좀비 상태와 좀비 이벤트를 각 접속자의 관심 셀에 맞춰 전송한다(§15.2). 서버 → 클라이언트 전용이며 이 모듈에는 클라이언트 → 서버 RPC가 없다. `network_service.gd`는 고치지 않았고 §14.5의 공개 헬퍼만 쓴다. 임시 가정은 docs/15 P2-80~P2-87.

| 구성 요소 | 파일 | 역할 |
|---|---|---|
| `ZombieNetModule` | `scripts/services/multiplayer/zombie_net_module.gd` | NetModule(노드 이름 `ZombieNet`, 모든 peer 동일). 서버: 스냅샷·이벤트 전송, join 조각. 클라이언트: 수신해 미러에 적용. `ServerComposition.install_net_modules`에서만 조립 |
| `ZombieNetProtocol` | `scripts/services/multiplayer/zombie_net_protocol.gd` | wire 형식. 서버 인코딩(보낼 필드 화이트리스트)과 클라이언트 검증을 같은 표로 처리하는 정적 함수 |
| `ClientZombieState` | `scripts/services/multiplayer/client_zombie_state.gd` | 클라이언트 미러(권한 없음, 서버로 돌려보내지 않음). `module.client_state` |
| `ZombieNetSettings` | `scripts/services/multiplayer/zombie_net_settings.gd`, `data/tuning/zombie_net_settings.tres` | 스냅샷 주기, 메시지 분할 크기, 미러 한도. `CompositionConfig.zombie_net`(서버·클라이언트 공통) |

메시지:

| 방향 | RPC / 조각 | 채널/모드 | 내용 |
|---|---|---|---|
| S→C | join 조각 `snapshot["modules"]["ZombieNet"]` = `{tick: int, event_sequence: int, rows: Array, looks?: Dictionary}` | 0 reliable(`_rpc_join_accepted` 안) | 관심 셀에 있는 좀비(시체 포함)의 행. `event_sequence`는 이 행들에 이미 반영된 마지막 이벤트 순번. 좀비 시스템이 없는 월드는 `{}` |
| S→C | `_rpc_zombie_snapshot(tick: int, rows: Array)` | 2 unreliable_ordered | 그 접속자가 아는 좀비의 행을 `snapshot_rate_hz`(기본 10Hz)마다 전송. `snapshot_rows_per_message`(기본 12)행씩 나눠 같은 tick으로 보낸다. 좀비가 없으면 보내지 않는다 |
| S→C | `_rpc_zombie_events(tick: int, first_sequence: int, events: Array)` | 0 reliable | 매 서버 틱 `ZombieService.drain_events()`를 비워 발생 순서대로 전송. `events[i]`의 순번은 `first_sequence + i`. `events_per_message`(기본 32)개씩 나눈다 |

- 행: `[zombie_id: String, position: Vector3, yaw: float, state: int, health_fraction: float, type: String]`. `state`는 `ZombieState.STATE_NAMES`의 번호(0 idle, 1 investigate, 2 chase, 3 attack, 4 search, 5 dormant, 6 dead, 7 rising), `health_fraction`은 0~1(그 종류의 최대 체력에 대한 비율), `type`은 좀비 종류 ID(F-2, docs/02 §6.5. `normal`, `runner`). 순서는 서버 스폰 순서. F-2부터 `zombie_spawned`와 `zombie_entered`에도 `type`이 있다(프로토콜 27).
- 이벤트: §14.9의 좀비 이벤트 Dictionary 그대로(`event_type`, `zombie_id`, `world_time` + 종류별 필드). 서버는 `ZombieNetProtocol`의 필수·선택·비공개 필드 표에 적힌 필드만 복사해 보내므로 좀비 서비스에 필드가 늘어도 표에 올리기 전에는 전송되지 않는다. 정수는 실수로 바꿔 보낸다.
- **일어나는 중(프로토콜 36, 2026-12-21)**. 좀비를 처음 알릴 때 그 좀비가 `rising`이면 일어난 지 몇 초인지 함께 보낸다: `zombie_spawned.rise_elapsed`, `zombie_entered.rise_elapsed`, 접속 조각의 `rising[zombie_id]`(0 이상의 유한한 실수. 아니면 생략). 채널 2의 행은 상태 번호 7만 싣는다. 클라이언트 `ClientZombieState.rise_elapsed_sec(zombie_id, tick_rate)`는 받은 값에 그 뒤 서버 틱을 더하므로, 늦게 들어온 사람과 다시 가까이 온 사람도 같은 순간을 본다. 누구였는지는 싣지 않는다(ADR-009).
- **외모(프로토콜 29, 2026-12-16)**. 서버만 `look = {appearance: {슬롯 ID: 선택 ID}, outfit: {top, bottom, shoes, hat}, origin?: player|npc}`을 정한다. `origin`은 되살아난 좀비의 화면 기준 키를 고르는 선택 키다(2026-12-16). 생전 이름과 플레이어·NPC ID는 넣지 않는다. 채널 0에서 처음 알릴 때만 보낸다. 접속 조각은 행에 속하는 좀비의 `looks[zombie_id]`, 생성과 관심 영역 진입은 `zombie_spawned.look`과 `zombie_entered.look`을 쓴다. 일반 좀비는 생략하며 채널 2의 6칸 행은 유지한다. 상세 외형 생존자가 변한 좀비는 `detail`(그 순간 `WardrobeService.display_look`, 46항목 정수 문서)과 `wear`(`GroomingService.visible_document`)를 함께 싣는다(프로토콜 33, C안 5단계, 아래 "감염 사망자의 상세 외형 좀비").
- `Kind.LOOK`은 두 사전 외 필드를 거부한다. 외형은 현행 카탈로그 전체(현재 13칸, 상한 16), 키와 값은 각 16자 이하 문자열이다. 옷은 지정한 네 칸의 유효한 ID만 받으며 빈 모자도 허용한다. 잘못된 이벤트는 그 순번만 소비하고 경고를 남긴다. 접속 조각의 잘못된 외모는 해당 항목만 버린다.
- `ZombieNetModule.client_look(zombie_id)`는 읽기 전용 외모를 반환한다. 없으면 `{}`다. 스냅샷 갱신과 독립이며 `zombie_left`·`zombie_removed`에서 지우고 재접속 시 교체한다. 4b에서 미러의 `changed` 이후 읽는다. `zombie_added` 시점에도 그 이벤트의 외모를 이미 안다(C안 5단계, `ClientZombieState.event_arriving`이 검증을 통과한 이벤트를 적용하기 직전에 알린다).
- 정보 공개(docs/15 P2-9, P2-85): `zombie_attacked`의 `infection`(감염 판정 결과)과 `target_health_after`(정확한 체력)는 `target_id` 플레이어에게 보내는 사본에만 들어 있다. 다른 클라이언트는 그 두 필드가 없는 같은 이벤트(대상, `wound_type`, `body_part`, `damage`, `target_died`)를 같은 순번으로 받는다.
- tick: 이 모듈의 서버 physics 틱 번호. 한 틱 안에서 이벤트를 먼저 보내고 스냅샷을 나중에 만들므로 tick T 스냅샷은 tick T 이하 이벤트를 모두 반영한다.
- 순번: 서버 시작 후 1부터 증가(저장하지 않음). join 조각을 만들 때 좀비 서비스에 남아 있던 이벤트도 먼저 비워 순번을 매기고 다음 틱에 보내며, 새로 접속한 클라이언트는 `event_sequence` 이하 순번을 건너뛴다. 그래서 join 조각과 이후 이벤트 사이에 빠지거나 두 번 적용되는 이벤트가 없다.
- 이 모듈이 `drain_events()`의 유일한 소비자다. 서버 쪽 다른 코드가 좀비 이벤트를 받아야 하면 `ZombieNetModule.server_events_drained(events: Array[Dictionary])` 시그널(서버 전용, 걸러지지 않은 원본 이벤트)을 쓴다.

클라이언트 미러 `ClientZombieState`(`(network.get_module(ZombieNetModule.MODULE_NAME) as ZombieNetModule).client_state`):

| API | 계약 |
|---|---|
| `zombies: Dictionary[String, Dictionary]`, `get_zombie(id) -> Dictionary`, `has_zombie(id)`, `zombie_ids() -> PackedStringArray`, `zombie_count()` | `zombie_id → {position: Vector3, yaw: float, state: String(STATE_NAMES 이름), health_fraction: float}`. 서버 스폰 순서. 모르는 ID는 `{}`. 읽기 전용 |
| 시그널 `changed`, `zombie_added(zombie_id)`, `zombie_removed(zombie_id)`, `event_received(event)` | `changed`는 미러 값이 실제로 바뀐 메시지마다 한 번. `event_received`는 검증을 통과한 이벤트마다 서버 순서대로, 미러를 고친 뒤에 발생 |
| `recent_events() -> Array[Dictionary]`, `events_after(sequence) -> Array[Dictionary]` | 최근 이벤트(기본 256개)를 오래된 순으로. 각 이벤트에 `sequence`가 붙는다. 폴링하는 쪽은 처리한 마지막 순번을 기억했다가 `events_after`로 나머지를 받는다 |
| `last_snapshot_tick`, `last_event_sequence`, `rejected_payload_count`, `stale_snapshot_count`, `event_gap_count` | 진단값 |
| `apply_join(fragment)`, `apply_snapshot(tick, rows)`, `apply_events(tick, first_sequence, events)` → `""` 또는 사유 코드 | 모듈이 호출한다. 표시 계층은 호출하지 않는다 |

미러 규칙:

- 좀비의 생성·제거는 reliable 경로(join 조각, `zombie_spawned`, `zombie_removed`, `zombie_entered`, `zombie_left`)로만 일어난다. 스냅샷은 이미 있는 좀비만 고치므로 늦게 온 스냅샷이 제거된 좀비를 되살리지 못한다.
- 위치·방향·체력 비율은 가장 새 스냅샷을 따른다(tick이 더 오래된 스냅샷은 버림, 같은 tick은 분할 메시지라 허용). `zombie_died`는 상태를 `dead`, 체력 비율을 0으로 바로 바꾼다. `zombie_damaged`는 미러를 고치지 않고 체력 비율은 다음 스냅샷에서 갱신된다.
- 상태는 `zombie_state_changed`/`zombie_died` 이벤트로 즉시, 그 밖에는 스냅샷으로 갱신된다. 채널 0과 2는 서로 순서가 보장되지 않으므로, 어떤 좀비에 마지막으로 적용한 이벤트의 tick보다 오래된 스냅샷은 그 좀비의 위치·방향만 고치고 상태·체력 비율은 되돌리지 못한다.
- 검증: 클라이언트는 서버가 보낸 RPC만 받는다(`is_from_server()`, 아니면 무시하고 경고 로그). 받은 값은 타입, 길이(ID·문자열 64자, 메시지당 행 64개·이벤트 64개, 미러 1024마리), 유한값, 범위(|yaw| ≤ 2π, 체력 비율 0~1, 상태 번호)를 검사한다. 스냅샷은 한 행이라도 틀리면 메시지 전체를, 이벤트는 틀린 이벤트만 버린다(순번은 소모). 버린 페이로드는 경고 로그와 `rejected_payload_count`에 남고 미러는 바뀌지 않는다.
- 미러에는 보간·예측이 없다(화면 보간은 §14.15, 표시만). 움직이는 좀비의 미러는 `속도 × (스냅샷 주기 + 전달 지연)`만큼 뒤처질 수 있다(테스트 허용 오차: 추격 속도 × 스냅샷 2주기 = 0.64m, 멈춘 좀비는 서버 값과 같음. docs/15 P2-84).

프로토콜: RPC 2개와 join 조각이 추가됐지만 N1 묶음(N1a·N1b·N1c)을 병합하면서 `BuildInfo.PROTOCOL_VERSION`을 3으로 올렸다.

테스트: `tests/integration/zombie_net_test.gd`(서버 1 + 클라이언트 1~2, 실제 localhost ENet: 추격·공격 중 미러 수렴과 이벤트 순서, 늦은 접속, 개발용 좀비 12마리 join, 비공개 필드, 사망·제거, 오래된/위조/잘못된 페이로드, RPC 채널 설정), `tests/integration/zombie_net_state_test.gd`(네트워크 없이 미러·wire 형식: join 조각, tick 폐기, 이벤트 적용, 순번, 잘못된 페이로드, 한도, 메시지 크기).

### 14.14 생존 상태 네트워크 복제(P2-N1c)

`SurvivalNetModule`(노드 이름 `SurvivalNet`)은 `ServerComposition.install_net_modules`에서 서버와 모든 클라이언트에 같은 이름으로 설치한다. `NetworkService`는 수정하지 않으며 공개 seam만 쓴다. 이 절의 세 RPC는 서버→클라이언트이고 모두 채널 0 reliable ordered다(P2-T8에서 이 모듈에 클라이언트→서버 휴식 의도 RPC와 그 결과 RPC가 추가됐다, §14.23). 클라이언트 핸들러는 먼저 `network.is_from_server()`를 확인하며, 발신·타입·범위·공개 범위가 잘못된 DTO는 상태를 바꾸지 않고 경고 로그만 남긴다.

| RPC | 수신자 | 페이로드 |
|---|---|---|
| `_rpc_survival_owner_snapshot(snapshot)` | 해당 플레이어 본인 | 아래 owner snapshot. 설정 주기마다 비교하고 변경된 경우에만 전송 |
| `_rpc_survival_status(status)` | 접속 중 클라이언트 | `{player_id: String, alive: bool, resting: bool}`. 새 플레이어 접속 시 기존 미러 보강 |
| `_rpc_survival_events(events)` | 이벤트 공개 범위에 따른 본인/타인 | 검증된 이벤트 Dictionary 배열. 한 서버 틱에 peer별로 묶어 전송 |

접속 조각(`snapshot.modules.SurvivalNet`)과 본인 스냅샷의 스키마 버전은 3이다(P2-T4에서 `character_generation`을 추가하며 1 → 2, P2-T8에서 `resting`을 추가하며 2 → 3. 이전 형식은 클라이언트가 버린다). P2-T9부터 캐릭터가 없는 접속자(§14.24)의 접속 조각에는 `self`가 없다(`{schema_version, players}`). 미러는 이 형식을 받아 다른 플레이어의 공개 행만 채우고, 본인의 공개 행과 본인 스냅샷은 캐릭터가 생긴 뒤에 받는다.

```text
{
  schema_version: 3,
  self: <owner snapshot>,
  players: [{player_id: String, alive: bool, resting: bool}, ...]  # 접속 중인 전 플레이어
}

owner snapshot = {
  schema_version: 3, player_id: String, alive: bool,
  health: float, stamina: float,
  needs: {hunger: "good|caution|danger", thirst: ..., fatigue: ...},
  wounds: [Wound.to_dict(), ...],
  infection_stage: "none|latent|early|progressing|severe|terminal|zombified",
  character_generation: int >= 1,  # 그 플레이어의 몇 번째 캐릭터인지(§14.19). 본인만 받는다
  resting: bool                    # 누워 쉬는 중(§14.23). 같은 값이 공개 행에도 있다. 죽은 캐릭터는 항상 false
}
```

공개 범위는 docs/15 P2-9를 따른다. `scope: "owner"` 이벤트는 대상 본인에게만 가며 체력 변화, 상처 상세, 지혈, 생존 피해, 욕구 범주, 감염/저항/단계 변화/치료, 눕기·일어나기(일어난 원인 포함)를 포함할 수 있다. `scope: "public"`은 타인에게만 가며 아래 다섯 종류뿐이다(P2-T8에서 뒤의 둘이 추가됐다).

| 공개 이벤트 | 필드(`scope`, `event_type`, `player_id` 공통) |
|---|---|
| `player_wounded` | `body_part`, `wound_type`, `died`, `world_time` |
| `player_died` | `world_time`(원인 제외: 감염 사망 노출 방지) |
| `player_respawned` | `position: [x,y,z]`, `world_time` |
| `player_rest_started` | `world_time`(누웠다) |
| `player_rest_ended` | `world_time`(일어났다. 원인 제외) |

타인용 DTO에는 체력·피해 수치, wound 상세/심각도, 욕구, 감염 여부·단계·노출·원인을 넣지 않는다. `SurvivalService.drain_events()`는 JSON-safe 이벤트를 발생 순서로 반환하고 비우며, 설정 상한을 넘으면 좀비/전투 큐와 같이 가장 오래된 것부터 버리고 `dropped_event_count`를 올린다. `apply_damage`의 기존 `player_wounded` ActionResult 계약은 유지한다.

`ClientSurvivalState`는 권한 없는 순수 미러다. 공개 API는 `health()`, `stamina()`, `need_category(kind)`, `wounds()`, `infection_stage()`, `character_generation()`(P2-T4), `has_player(id)`, `is_alive(id)`, `is_resting(id)`(P2-T8, 본인과 다른 플레이어 모두), `last_respawn_position(id)`, `recent_events()`이며 변경 알림은 `changed`, `own_vitals_changed`, `player_alive_changed`, `player_resting_changed`(P2-T8), `event_received`, `player_respawned` 시그널이다. 최근 이벤트 목록은 설정된 개수만 보관한다. 수치는 `data/tuning/survival_net_settings.tres`와 `survival_settings.tres`에 있고 임시 결정은 docs/15 P2-70~P2-74다.

### 14.13 전투 네트워크 계약(P2-N1b, 모듈 `CombatNet`)

`scripts/services/multiplayer/`: `CombatNetModule`(NetModule, 노드 이름 `CombatNet`: 근접 공격 의도 RPC, 결과 응답, 전투 이벤트 복제, 클라이언트 표면), `ClientCombatState`(공개 전투 이벤트의 형식·검증과 최근 이벤트 목록. 클라이언트에서는 서버가 보낸 것의 미러, 서버 모듈에서는 자신이 보낸 것의 기록이며 어느 쪽도 권한이 없다), `CombatNetSettings`(`data/tuning/combat_net_settings.tres`). 조립은 `ServerComposition.install_net_modules`에서만 하고 `CompositionConfig`에 `combat_net` 필드가 추가됐다(`validate()`에 포함). `network_service.gd`는 수정하지 않았고 §14.5의 공개 헬퍼만 쓴다. 게임 규칙은 전부 `CombatService`(§14.10)에 있고 이 모듈은 전송·검증만 한다. 임시 가정은 docs/15 P2-60~P2-65.

**프로토콜 변경 있음**: 아래 RPC 3개와 join 스냅샷의 `modules.CombatNet` 조각이 새로 생겼다. N1 묶음을 병합하면서 `BuildInfo.PROTOCOL_VERSION`을 3으로 올렸다.

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_melee_attack(request_id: int, aim_yaw: float)` | 0 reliable | 아래 "요청 검증" 표 |
| S→요청자 | `_rpc_melee_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |
| S→전체 | `_rpc_combat_events(events: Array[Dictionary])` | 0 reliable | 서버 발신만 수용, 배열·항목 수 ≤ 64, 항목마다 아래 "공개 이벤트" 형식 검증과 순번 증가 |

요청: 클라이언트는 의도만 보낸다(자신이 붙인 요청 번호와 조준 방향). 플레이어·위치·대상·무기·피해 인자는 없다. 공격자는 보낸 peer의 플레이어(`NetworkService.sender_player_id()`)이고 나머지는 `CombatService.request_melee_attack(world, player_id, aim_yaw)`이 서버 상태에서 정한다. 다른 플레이어를 사칭할 수단이 없다는 것(인자가 둘뿐이고, 인자를 더 붙여 보내면 핸들러가 호출되지 않는다)은 테스트로 고정했다.

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 아무것도 바뀌지 않고 `NetworkService.rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`가 int가 아니거나 `aim_yaw`가 float가 아님(int·문자열·벡터·null 등) | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_aim_yaw` | NaN·무한 또는 `\|aim_yaw\|` > `CombatSettings.max_abs_aim_yaw`(전투 규칙과 같은 값) | 보냄 |
| 5 | `rate_limited` | peer별 토큰 버킷(`CombatNetSettings.melee_intent_rate_per_sec`/`melee_intent_burst`, 기본 4/s·버스트 4) 초과. 형식이 틀린 요청은 토큰을 쓰지 않는다(줍기와 같은 순서) | 보냄 |
| 6 | `combat_unavailable` | 월드에 전투 시스템이 없음(조립 오류) | 보냄 |
| 7 | `CombatService`의 사유(§14.10: `player_dead`, `attack_on_cooldown`, `not_enough_stamina` 등) | 전투 규칙이 거부. 정상 플레이에서 흔하므로 횟수만 세고 경고 로그는 남기지 않는다(`count_rejection`) | 보냄 |

결과는 요청자에게만 간다. 승인되면 `(request_id, true, "")`, 거부되면 `(request_id, false, 사유 코드)`. 결과에는 명중 여부가 없고, 명중·피해는 뒤이어 오는 이벤트로 안다.

전투 이벤트: 모듈은 매 서버 틱(`server_physics`) `CombatService.drain_events()`를 비운다. **이 모듈이 전투 이벤트 큐의 유일한 소비자다**(좀비 이벤트 큐는 건드리지 않는다). 각 이벤트를 공개 형식으로 바꿔 서버 세션 순번(`sequence`, 1부터 1씩 증가, 저장하지 않으며 서버를 다시 시작하면 1부터)을 붙이고, join을 마친 모든 peer에게 같은 내용을 같은 순서로 보낸다. 한 메시지에 `max_events_per_message`(기본 32, 프로토콜 상한 `CombatNetModule.MAX_EVENTS_PER_MESSAGE` = 64)개까지 담고 넘으면 여러 메시지로 나눈다. 서버는 보내기 전에 자기 이벤트를 클라이언트와 같은 검증(`ClientCombatState.validate_event`)에 통과시키며, 통과하지 못하거나 모듈이 모르는 이벤트 종류는 보내지 않고 오류 로그를 남긴다.

공개 이벤트 `melee_attack`(Dictionary, 문자열 키. 모든 클라이언트가 같은 값을 받는다):

| 필드 | 타입/범위 | 내용 |
|---|---|---|
| `sequence` | int ≥ 1 | 서버 세션 순번 |
| `event_type` | `"melee_attack"` | 다른 값은 클라이언트가 버린다 |
| `attacker_id` | String 1~64자 | 공격한 플레이어 ID |
| `weapon_id` | String 1~64자 | 무기 정의 ID |
| `aim_yaw` | float, [−π, π] | 조준 방향 |
| `position` | Vector3(유한값) | 공격 순간 공격자의 서버 위치(서버 이벤트의 `[x, y, z]`를 Vector3로 바꿔 보낸다) |
| `hit` | bool | 명중 여부 |
| `target_id` | String ≤ 64자 | 맞은 좀비 ID. `hit`이 false일 때만 `""` |
| `target_died` | bool | 이 공격으로 좀비가 죽었는지(`hit`이 false면 항상 false) |
| `world_time` | float ≥ 0 | 서버 월드 시각 |
| `damage`, `target_health_after` | float ≥ 0 | 들어간 피해와 맞은 뒤 좀비 체력. 둘은 항상 함께 있거나 함께 없다(`CombatNetSettings.broadcast_damage_numbers`, 기본 true) |

- 정보 공개(docs/15 P2-9, P2-62): `melee_attack`에는 플레이어의 비공개 상태(체력·스태미나·상처·감염)가 없다. 공격자 위치는 위치 스냅샷으로, 좀비 체력 비율은 좀비 스냅샷으로 이미 모두에게 가는 값이라 기본값은 전 필드 공개다. 피해 수치만 감추고 싶으면 `broadcast_damage_numbers`를 끈다(공격자 본인에게도 가지 않는다). 서버 이벤트에 필드가 추가되어도 위 표에 없는 필드는 전송되지 않는다(허용 목록 방식).
- 순서 보장: 모두 채널 0(reliable ordered)이므로 (1) 한 요청의 결과는 그 공격의 이벤트보다 먼저 도착하고, (2) 이벤트는 서버가 판정한 순서로 모든 클라이언트에 같은 순서로 도착하며, (3) join 스냅샷보다 뒤에 온다. 이벤트에는 요청 번호가 없다. 자기 공격의 이벤트는 `attacker_id`가 자기 ID인 것이고, 승인된 요청 순서와 같은 순서로 온다.
- 늦게 접속한 클라이언트: 지난 이벤트를 다시 보내지 않는다. join 스냅샷의 `modules.CombatNet` = `{last_sequence: int}`(이미 보낸 가장 새 순번)를 기준으로 그 뒤 순번부터 받는다. 클라이언트는 순번이 마지막으로 받은 것보다 크지 않은 이벤트를 버린다.
- 거리 필터가 없다: 접속 중인 모든 클라이언트가 월드 어디서 난 전투 이벤트든 받는다(docs/15 P2-62).

클라이언트 표면(`network.get_module(CombatNetModule.MODULE_NAME) as CombatNetModule`, 프레젠테이션이 사용):

| API | 계약 |
|---|---|
| `request_melee_attack(aim_yaw: float) -> int` | 요청을 보내고 요청 번호(1부터)를 돌려준다. join 전이거나 클라이언트가 아니면 아무것도 보내지 않고 `CombatNetModule.NO_REQUEST`(0). 쿨다운·스태미나를 클라이언트에서 미리 판단하지 않는다 |
| `signal melee_result(request_id: int, ok: bool, reason: String)` | 자기 요청의 결과 |
| `signal combat_event(event: Dictionary)` | 검증을 통과한 공개 이벤트(사본), 서버 순서대로 |
| `recent_events() -> Array[Dictionary]`, `last_event_sequence() -> int` | 최근 이벤트(사본, 오래된 순, `recent_event_capacity` 기본 64개)와 가장 새 순번. 미러이며 권한이 없다 |
| `events: ClientCombatState`(`changed` 시그널), `rejected_event_count` | 미러 객체, 형식이 틀려 버린 페이로드 수(진단) |
| `send_raw_melee_request(request_id, aim_yaw)` | 클라이언트 쪽 검사 없이 그대로 보낸다(테스트 전용: 조작된 요청을 실제 RPC 경로로) |

- 서버 전용 RPC를 클라이언트가 보내는 경우: 결과·이벤트 RPC는 `@rpc("authority")`라 엔진이 서버 아닌 발신자를 거부하고, 핸들러도 `network.is_from_server()`를 다시 확인한다. 클라이언트끼리는 직접 닿지 않는다(서버 relay 비활성). 요청 RPC 핸들러는 서버가 아니면 아무것도 하지 않는다.
- 테스트: `tests/integration/combat_net_test.gd`(서버 1 + 클라이언트 2~3, 실제 ENet. 공격 → 서버 좀비 체력 감소·요청자만 결과·두 클라이언트와 서버 기록이 같은 이벤트, 좀비가 죽을 때까지의 이벤트 열 일치, 쿨다운·스태미나·사망 거부, 조작된 요청 13종과 거부 카운터·서버 상태 불변, join 전 요청, 빈도 초과와 peer별 버킷, 클라이언트가 보낸 서버 전용 RPC 무시, 사칭 불가, 늦은 접속, 한 틱의 이벤트 분할 전송과 피해 수치 비공개 설정, 서버가 보낸 형식 오류 페이로드를 클라이언트가 버림, 기본 설정·조립·RPC 설정, 공개 형식 변환과 검증 규칙).

### 14.15 클라이언트 좀비·생존 표시와 공격 입력(P2-N2)

`ClientView`는 클라이언트 역할에서만 지연 로드되는 `client_view.tscn` 안에서 실행된다. 서버 bootstrap은 이 씬과 `scripts/presentation/**`, `ClientPresentationSettings`를 로드하지 않는다. 오프라인 클라이언트에서는 `GameBootstrap.get_network()`가 null이므로 빈 월드와 버전 라벨만 표시하며 미러 접근이나 RPC를 하지 않는다.

표시 계층은 `NetworkService.get_module()` 공개 seam으로 다음 읽기/전송 표면만 연결한다.

| 모듈/미러 | 사용 표면 | 클라이언트 동작 |
|---|---|---|
| `ZombieNetModule.client_state` | `zombie_added`, `zombie_removed`, `changed`, `event_received`, `zombie_ids/get_zombie/recent_events` | 캡슐 생성·제거·위치/yaw/상태 색 갱신, 좀비 공격 로그 |
| `SurvivalNetModule.client_state` | `changed`, `health/stamina/need_category/wounds/infection_stage/is_alive` | 플레이어 생존/사망 캡슐과 본인 HUD 갱신 |
| `CombatNetModule` / `ClientCombatState` | `request_melee_attack`, `melee_result`, `combat_event`, `recent_events` | 카메라 yaw 의도 전송, 서버 결과와 공개 전투 이벤트 표시 |

플레이어와 NPC는 미러의 가장 최근 위치를 그대로 사용한다. 좀비는 화면에서만 보간한다(2026-12-21, docs/15 ZS-02·ZS-03). `ClientView`가 좀비마다 `SnapshotTrack`(노드 없는 순수 계산)을 하나씩 두고, 매 프레임 지금 그려진 자리에서 가장 최근 스냅샷 자리까지 마지막 두 스냅샷의 서버 시간 간격 동안 옮긴다. yaw는 짧은 쪽으로 돈다. 다음 스냅샷이 늦거나 빠지면 마지막 자리에서 멈춘다. 처음 보이거나 관심 범위에 다시 들어온 좀비, 한 번에 3m 넘게 옮겨진 좀비, 죽은 좀비는 곧바로 그 자리에 그린다. 매 프레임 바꾸는 것은 위치와 yaw(캡슐 묶음은 인스턴스 변환)뿐이고, 외형·클립·걸음 배속·시야 판정은 전처럼 미러로 정한다. 타격 효과는 그려진 좀비 자리에 나온다. 보간한 위치는 게임 판정에 쓰지 않는다. 외삽·예측은 없고, 시체는 X축으로 기울여 눕힌다. 좀비의 `idle/investigate/chase/attack/search/dormant/dead` 색과 임시 크기, 사망 플레이어 색은 `data/tuning/client_presentation_settings.tres`에 있다. 플레이어의 살아 있는 로컬/원격 색과 크기는 기존 `camera_settings.tres`를 유지한다. P2-T9부터 플레이어 캡슐의 색과 크기는 캐릭터의 외형(상의 색, 키, 체형)에서 오고 캡슐 위에 이름표가 붙는다(§14.24). `camera_settings.tres`의 색과 크기는 캐릭터 행이 없는 플레이어의 기본 캡슐과 배율의 기준값으로 쓰인다.

HUD는 owner 미러가 존재할 때만 체력·스태미나 수치, 세 욕구 범주, 감염 단계, 상처 수/출혈, 사망 문구를 만든다. P2-T4부터 첫 줄에 "캐릭터 #N"(본인 미러의 세대 번호)이 붙고 사망 문구는 영구 사망 안내다(§14.19). 다른 플레이어의 owner 상태를 추론하거나 표시하지 않는다. 최근 이벤트 로그는 `ClientCombatState`와 `ClientZombieState`가 보관한 서버 이벤트만 사용하며, 좀비 공격의 `infection`은 `target_id == local_player_id`이고 해당 필드가 있을 때만 문자열로 만든다.

`ClientInputActions`는 공격 액션을 중복 없이 등록한다. `AttackIntentPolicy`는 연결된 클라이언트에서 설정된 최소 간격만 지났는지 판단하는 노드 없는 로컬 flood guard이며, 쿨다운·스태미나·명중·피해는 판단하지 않는다. 통과하면 `CombatNetModule.request_melee_attack(_yaw)`만 호출한다(yaw 0 = −Z). 마지막 `melee_result`의 승인 또는 서버 사유 코드를 설정 시간 동안 HUD에 표시한다.

`ClientPresentationFormatter`, `AttackIntentPolicy`는 노드 없는 `RefCounted`이며 상태→색, 생존 HUD 문구, 공개 이벤트/공격 결과 문구, 최소 전송 간격을 단위 테스트한다. 임시 결정은 docs/15 §8 P2-90~P2-93에 기록한다.

### 14.16 달력 시간과 행동 시간(P2-T1, docs/00 ADR-006)

서버 시간은 두 축이다. 둘 다 `WorldClock`(`ServerWorld.clock`) 하나가 진행하고 저장한다. 이 절이 §14.6·§14.8~§14.11의 시간 단위 서술보다 우선한다. 임시 가정은 docs/15 §9(P2-100~P2-109).

| 축 | 시각(`WorldClock`) | 틱 증분 | 단위 | 이 축을 쓰는 것 |
|---|---|---|---|---|
| 달력 시간 | `world_time_sec` | `world_delta` = 실제 초 × `time_scale` | 월드초. 기본 배율 24(실제 1시간 = 월드 하루, `data/tuning/world_clock_settings.tres`) | 허기·갈증·피로 증가, 감염 단계 지속 시간과 단계별 체력 감소, 출혈, 자연 체력·상처 회복, 굶주림·탈수 피해. 모든 시스템 이벤트의 `world_time`, 상처·감염의 `*_world_time` 필드 |
| 행동 시간 | `action_time_sec` | `action_delta` = 실제 초 | 실제 초(배율과 무관) | 좀비의 모든 시간·속도(AI 주기, 이동, 공격 선딜·쿨다운, 조사·수색, 배회 대기, 시체 제거), 소음 수명·시간 감쇠, 근접 공격 쿨다운, 발소리의 속도 판정, 스태미나 회복, 리스폰 대기, 생존 피해 이벤트를 묶는 간격(P2-88) |

- 일시정지: 접속자가 0명이고 `pause_when_empty`이면 두 시각이 함께 멈추고 두 증분 모두 0이다. 그 밖에는 `world_delta` = `action_delta` × `time_scale`이다. `WorldClock.step(real_delta, any_online)`은 예전처럼 달력 증분을 돌려주고, 같은 틱의 두 증분은 `last_world_delta`/`last_action_delta`로 읽는다. `WorldClock.new()`는 배율 1인 시계이고(테스트용 기본), 게임 시계는 `WorldClockSettings.create_clock()`이 만든다(스크립트 기본값도 24).
- `ServerSystem.step` 계약 결정: 매개변수를 늘리지 않고 두 번째 매개변수의 뜻을 바꿨다. `step(world, action_delta, world_delta)`. 예전의 `real_delta`는 일시정지 중에도 실제 틱 길이였는데, 이제 `action_delta`는 일시정지 중 0이다. 이유: (1) 오버라이드의 매개변수 수가 그대로라 기존 시스템·테스트 더블·다른 브랜치에서 추가되는 시스템이 수정 없이 컴파일된다(GDScript는 매개변수 수가 다른 오버라이드를 오류로 처리한다). (2) 증분을 시계의 상태가 아니라 인자로 받으므로 `step`을 직접 부르는 단위 테스트가 입력만으로 결정된다. (3) 멈춘 월드에서 시스템이 실제 시간을 쓰는 길이 없어진다(일시정지 중 실제 틱 길이를 쓰던 시스템은 없었다). 기한·타임스탬프는 시스템이 생성자에서 받은 `WorldClock`의 `action_time_sec`/`world_time_sec`로 읽는다. 일시정지와 무관한 벽시계 시간이 필요한 일(자동 저장, 스냅샷 주기, 요청 빈도 제한, 입력 타임아웃)은 지금처럼 `NetModule.server_physics(delta)`와 `NetworkService`가 맡는다. `ServerWorld.step_systems(real_delta)`의 반환값은 그대로 달력 증분이다.
- 이벤트의 `world_time`: 생존·좀비·전투 이벤트 모두 달력 시각(`world_time_sec`)이다. 필드 이름과 RPC 페이로드 형식은 바뀌지 않았고, 서로 다른 시스템의 이벤트를 같은 축에서 순서대로 놓을 수 있다. 두 시각은 같은 틱에 함께 늘어나므로 어느 쪽으로도 순서는 같다. 행동 시간 시스템의 간격을 이벤트로 재려면 `world_time` 차이를 배율로 나누거나 서버의 `action_time_sec`를 읽는다. 소음의 `event_time`과 `query_audible(position, hearing_multiplier, since_time)`의 `since_time`은 행동 시각이다(소음은 복제하지 않는다).

시스템별 내부 시각:

| 시스템 | 행동 시각으로 두는 값 | 달력 시각으로 두는 값 |
|---|---|---|
| `survival` | `PlayerVitals.died_at_action_time`(저장, 리스폰 기한의 기준), 아직 내보내지 않은 피해의 시작 시각(저장 안 함) | 이벤트 `world_time`, `PlayerVitals.died_at_world_time`, `Wound.created_at_world_time`, `InfectionState.infected_at_world_time`·`stage_entered_at_world_time`·`stage_elapsed_world_sec` |
| `noise` | `NoiseEvent.event_time`, 수명·감쇠 | 없음 |
| `player_noise` | 속도 판정에 쓰는 틱 길이 | 없음 |
| `zombie` | `ZombieState.state_until`·`attack_ready_at`·`next_wander_at`·`last_noise_time`·`died_at`(모두 저장), AI 스케줄러 | 이벤트 `world_time` |
| `combat` | 플레이어별 다음 공격 가능 시각(저장 안 함), `cooldown_remaining`의 반환값(실제 초) | 이벤트 `world_time` |

- 생존의 구간 적분: `_advance_player`는 그대로 한 틱의 달력 구간을 욕구 임계·감염 단계·사망·리스폰 경계에서 나눠 적분한다. 한 틱 안에서는 두 시각이 직선으로 함께 늘어나므로(행동 = 틱 시작 행동 시각 + (달력 − 틱 시작 달력 시각) × `action_delta / world_delta`) 행동 시간 항목을 그 비율로 바꿔 넣는다. 스태미나 회복량 = 초당 회복 × 욕구·감염 배율 × 구간의 행동 시간, 리스폰 시각 = `died_at_action_time + respawn_delay_sec`에 해당하는 달력 시각, 피해 이벤트는 행동 시간으로 `survival_damage_event_interval_sec`가 지나면 낸다. 그래서 배율이 1이 아니어도 틱 크기와 무관하다(허용 오차 1e-3, 배율 24에서 틱 1/60초~25초 비교 테스트). 리스폰 기한을 행동 시각으로 저장하므로 배율 설정이 바뀌어도 대기 시간이 달라지지 않는다.
- 저장: world_state.json 스키마 v3이 `action_time_sec`를 추가한다. v2 → v3 마이그레이션은 `action_time_sec = world_time_sec`로 둔다(P2-T1 전에는 시계가 하나였고 배율 1이었으므로, 그 시계로 저장된 좀비 기한이 그대로 맞는다. docs/15 P2-102). 현재 스키마 문서에 `action_time_sec`가 없거나 음수·비수치면 월드 복구를 실패시킨다. 생존 fragment 스키마 v4가 `died_at_action_time`을 추가한다. v1~v3 fragment는 그대로 읽고, 그 안의 사망한 플레이어는 다음 접속 순간부터 리스폰 대기를 새로 센다. 좀비·전투 문서의 스키마 버전은 그대로다(필드와 단위가 같고 기준 시계만 바뀌었으며 마이그레이션이 두 시계를 같은 값에서 시작시킨다).
- 설정 이름: 뜻이 실제 초로 바뀐 세 항목의 이름을 바꿨다. `stamina_regen_per_world_sec` → `stamina_regen_per_sec`, `respawn_delay_world_sec` → `respawn_delay_sec`, `survival_damage_event_interval_world_sec` → `survival_damage_event_interval_sec`. `SurvivalSettings`에서 `world_sec`·`hours`가 든 이름은 달력 시간, `_sec`로만 끝나는 이름은 실제 초다. 좀비·소음·전투·발소리 설정은 이름이 원래 `_sec`·`_mps`라 그대로이고 주석의 단위만 고쳤다.
- 테스트: `tests/unit/time_axes_test.gd`. 같은 실제 시간을 배율 1과 24로 돌려 행동 시간 결과(좀비 이동 거리·공격 틱·조사/수색 전환·시체 제거, 발소리 수, 소음 만료 틱, 근접 공격 승인 틱, 스태미나, 리스폰 틱, 피해 이벤트 수)는 같고 달력 시간 결과(욕구, 감염 경과, 출혈 피해, 체력·상처 회복)는 24배임을 비교한다. 접속자 0명일 때 두 시각 정지, 이벤트 `world_time`이 달력 시각임, 두 시각의 저장 → 재생성 → 로드, 저장된 좀비 공격 기한과 리스폰 기한이 재시작 뒤에도 남은 시간만큼 흐르는지, P2-T1 이전 저장(월드 v2, 생존 fragment v3)의 마이그레이션, 배율 24에서의 생존 구간 적분을 포함한다. Phase 2 수용 시나리오는 기본 배율 24로 실행된다.
### 14.17 인벤토리 변화 복제 기반(P2-T2, 모듈 `InventoryNet`)

Phase 1에는 "월드 아이템을 줍는다" 한 방향만 있었다. 이 절은 반대 방향(아이템이 인벤토리에서 월드로 가거나 인벤토리에서 없어지는 변화)의 서버 트랜잭션과 복제를 정한다. 먹기(P2-T3, §14.18)와 영구 사망(P2-T4, §14.19)은 이 절의 서버 API를 호출하는 후속 티켓이다. 임시 가정은 docs/15 §10 P2-110~P2-119.

구성: `InventoryService`(트랜잭션 3개와 `transaction_committed` 시그널 추가), `ServerWorld`(줍기 옆의 래퍼 3개), `InventoryNetModule`(NetModule, 노드 이름 `InventoryNet`: 내려놓기 의도 RPC, 결과 응답, 변화 복제, 클라이언트 표면), `InventoryNetSettings`(`data/tuning/inventory_net_settings.tres`), `ClientWorldState`(미러 적용 메서드 추가). 조립은 `ServerComposition.install_net_modules`에서만 하고 `CompositionConfig`에 `inventory_net` 필드가 추가됐다(`validate()`에 포함). `network_service.gd`는 수정하지 않았고 §14.5의 공개 헬퍼만 쓴다.

**프로토콜 변경 있음**: 아래 RPC 5개가 새로 생겨 `BuildInfo.PROTOCOL_VERSION`을 4로 올렸다. join 스냅샷 형식은 그대로다(`modules.InventoryNet` 조각은 빈 객체).

#### 서버 트랜잭션(`InventoryService`, 서버 전용)

모두 `ActionResult`를 돌려준다. 실패하면 사유 코드만 있고 상태는 아무것도 바뀌지 않는다(검사를 전부 마친 뒤에만 반영). 성공하면 `event`에 확정된 사실이 들어 있다.

| 메서드 | 동작 | 성공 이벤트(`event`) | 실패 사유 |
|---|---|---|---|
| `drop_item(inventory_id, item_instance_id, cell_id, position: Vector3)` | 들고 있는 아이템 하나(스택 전체)를 월드의 `position`에 놓는다. `location_type` = `world`, `location_id` = `cell_id`, `slot_id` 비움 | `items_dropped` | `unknown_inventory`, `unknown_item`, `item_not_in_inventory`, `bad_cell`, `bad_position` |
| `drop_all_items(inventory_id, cell_id, position: Vector3)` | 그 인벤토리의 모든 아이템을 한 위치에 놓는다(전부 또는 전무). 빈 인벤토리는 성공이고 이벤트 목록이 비며 시그널을 내지 않는다 | `items_dropped` | `unknown_inventory`, `bad_cell`, `bad_position` |
| `remove_item(inventory_id, item_instance_id, quantity: int)` | 들고 있는 아이템에서 `quantity`개를 게임에서 없앤다. 남으면 수량만 줄고, 0이 되면 인스턴스를 지우고 `EntityRegistry.remove`로 ID를 tombstone 처리한다(재사용 불가, docs/14 §1) | `item_removed` | `unknown_inventory`, `unknown_item`, `item_not_in_inventory`, `bad_quantity` |

- `item_not_in_inventory`: 아이템은 있지만 그 인벤토리에 들어 있지 않다(월드에 놓여 있거나 다른 인벤토리에 있다). `bad_quantity`: 1 미만이거나 스택 수량 초과. `bad_position`: 유한값이 아니거나 `|x|`, `|z|`가 월드 반폭을 넘는다(반폭은 생성자 5번째 인자 `world_half_extent_m`, 기본값 무제한. `ServerWorld`가 `GameplaySettings.world_half_extent_m`을 넘긴다). `bad_cell`: 빈 셀 ID.
- 이벤트 형식(JSON-safe): `items_dropped` = `{event_type, inventory_id, item_instance_ids: Array[String](슬롯 순서), cell_id, position: [x, y, z]}`, `item_removed` = `{event_type, inventory_id, item_instance_id, definition_id, removed_quantity, remaining_quantity}`(`remaining_quantity` 0 = 인스턴스 삭제됨).
- `signal transaction_committed(event: Dictionary)`: 확정된 트랜잭션마다(줍기 `item_picked_up` 포함) 상태 반영이 끝난 직후, 확정 순서대로, 동기적으로 한 번 나온다. 인자는 이벤트의 사본이다. 실패한 요청은 내지 않는다.
- P2-T14에서 네 번째 트랜잭션 `transfer_item`(한 인벤토리에서 다른 인벤토리로, 이벤트 `item_transferred`)이 추가됐다. 계약과 복제는 §14.28.
- **P2-T15에서 바뀐 것(§14.29가 우선한다)**: `drop_item`에 수량 인자가 붙어 묶음의 일부를 내려놓을 수 있고(새 이벤트 `item_units_dropped`), `try_pickup`은 주운 수량을 들고 있는 같은 종류 묶음에 먼저 합치며(`item_picked_up` 이벤트에 `definition_id`, `quantity`, `merged` 추가), 내려놓기 의도 RPC는 `_rpc_request_drop(request_id, item_instance_id, quantity)`가 됐다. 이 절의 표와 "수량 인자는 없다"는 설명은 P2-T2 시점의 것이다.
- P2-T16에서 다섯 번째 트랜잭션 `exchange_items`(두 인벤토리가 서로 아이템을 주는 교환, 이벤트 `items_exchanged`)와 `InventoryNetModule.flush_pending_save`가 추가됐다. 계약과 복제는 §14.30.
- 보조: `item_count()`(존재하는 인스턴스 수). 저장 형식은 바뀌지 않았다: 내려놓은 아이템의 좌표는 기존대로 world_state `inventory.world_item_positions`(docs/15 P1-7)에, 삭제된 ID는 world_state `tombstones`에, 다음 순번은 `next_entity_sequence`에 들어간다.

`ServerWorld` 래퍼(위치·셀·인벤토리 ID는 서버 상태에서 채운다. 셀은 놓이는 위치의 셀(`ServerWorld.cell_id_at`. P3-1 전에는 모든 아이템이 `DevWorldSeed.DEV_CELL_ID`였다, §15.1), 위치는 `clamp_to_world(플레이어 위치)`):

| 메서드 | 대상 | 추가 실패 사유 |
|---|---|---|
| `try_drop_item(player_id, item_instance_id)` | 접속 중인 플레이어(의도 처리용) | `not_online`, 시스템이 막는 사유(`player_dead`, P2-T4 §14.19. `player_resting`, P2-T8 §14.23. `try_pickup`도 같다) |
| `drop_all_player_items(player_id)` | 알려진 플레이어(오프라인 포함, 서버 규칙용) | `unknown_player` |
| `remove_player_item(player_id, item_instance_id, quantity)` | 알려진 플레이어(오프라인 포함, 서버 규칙용) | `unknown_player` |

#### 네트워크 메시지

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_drop(request_id: int, item_instance_id: String)` | 0 reliable | 아래 "요청 검증" 표 |
| S→요청자 | `_rpc_drop_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |
| S→전체 | `_rpc_world_items_added(items: Array[Dictionary])` | 0 reliable | 서버 발신만 수용, 배열·항목 수 ≤ 64, 항목마다 `{item_instance_id: String 1~64자, definition_id: snake_case String ≤ 64자, quantity: int ≥ 1, position: Vector3(유한값)}`(join 스냅샷 `world_items` 항목과 같은 형식). 무엇이 붙은 총이면 `attachments`(부착물 ID 목록, `ItemInstance.are_attachments`)가 더 있다. 없어도 되는 필드라 프로토콜 번호는 그대로다(2026-12-30) |
| S→소유자 | `_rpc_inventory_items_removed(item_instance_ids: Array[String])` | 0 reliable | 서버 발신만 수용, 배열·항목 수 ≤ 64, 항목마다 String 1~64자 |
| S→소유자 | `_rpc_inventory_item_changed(item: Dictionary)` | 0 reliable | 서버 발신만 수용, `ItemInstance.validate_dict` 통과, ID ≤ 64자, `location_type` = `inventory` |

요청: 클라이언트는 의도만 보낸다(자신이 붙인 요청 번호와 아이템 인스턴스 ID). 위치·소유자·수량 인자는 없다. 행위자는 보낸 peer의 플레이어(`NetworkService.sender_player_id()`)이고 놓이는 위치는 서버가 아는 그 플레이어의 위치다. 인자를 더 붙여 보낸 호출은 엔진이 거부해 핸들러에 닿지 않는다(테스트로 고정).

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 아무것도 바뀌지 않고 `NetworkService.rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드(카운터) | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`가 int가 아니거나 `item_instance_id`가 String이 아님 | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_item_id` | ID가 비었거나 64자 초과(줍기와 같은 규칙, `IntentValidator.validate_pickup`) | 보냄 |
| 5 | `rate_limited` | peer별 토큰 버킷(`InventoryNetSettings.drop_intent_rate_per_sec`/`drop_intent_burst`, 기본 4/s·버스트 4) 초과. 형식이 틀린 요청은 토큰을 쓰지 않는다 | 보냄 |
| 6 | `player_dead` | 생존 시스템이 있고 요청자가 살아 있지 않음(`SurvivalService.is_alive`). 생존 시스템이 없는 월드에서는 검사하지 않는다 | 보냄 |
| 7 | 트랜잭션 사유(`item_not_in_inventory`, `unknown_item`, `not_online`, `bad_position` 등) | `ServerWorld.try_drop_item`이 거부 | 보냄. 단 `unknown_item`은 요청자에게 `item_not_in_inventory`로 알린다 |

- 1~5는 `reject_intent`(횟수 + 경고 로그), 6~7은 정상 플레이에서 생길 수 있어 `count_rejection`(횟수만)으로 기록한다. 카운터에는 서버 내부 사유(`unknown_item` 포함)가 그대로 남는다.
- 정보 공개: 요청자는 자기가 들고 있지 않은 ID에 대해 "없는 ID"와 "남이 들고 있거나 월드에 있는 ID"를 구별할 수 없다(`InventoryNetModule.public_reason`).
- 결과는 요청자에게만 간다. 승인되면 `(request_id, true, "")`, 거부되면 `(request_id, false, 사유 코드)`.

복제: 모듈은 서버에서 `InventoryService.transaction_committed`를 듣고 **확정되는 그 자리에서** 보낸다(큐에 모았다가 틱 끝에 보내지 않는다). 그래서 이 모듈의 메시지와 `NetworkService`가 직접 보내는 줍기 메시지(`_rpc_world_item_removed`, `_rpc_inventory_item`)가 같은 채널 0에서 서버가 확정한 순서 그대로 나간다. A가 내려놓은 아이템을 B가 같은 틱에 주워도 모든 클라이언트는 "월드에 추가 → 월드에서 제거" 순서로 받는다. 누가 트랜잭션을 불렀는지는 상관없다: 이 모듈의 내려놓기 의도, 서버 규칙이 부른 `ServerWorld.drop_all_player_items`/`remove_player_item`, `InventoryService` 직접 호출이 모두 같은 경로로 복제된다.

| 서버에서 확정된 사실 | 소유자(그 인벤토리의 접속 중인 플레이어)에게 | 접속 중인 모든 peer에게 |
|---|---|---|
| `items_dropped` | `_rpc_inventory_items_removed`(빠진 ID) 먼저 | 이어서 `_rpc_world_items_added`(정의 ID, 수량, 위치) |
| `item_removed`, 수량이 남음 | `_rpc_inventory_item_changed`(줄어든 `ItemInstance`) | 보내지 않음 |
| `item_removed`, 0이 됨 | `_rpc_inventory_items_removed`(그 ID) | 보내지 않음 |
| `item_picked_up` | (이 모듈은 보내지 않는다. RPC 줍기는 `NetworkService`가 복제한다) | — |

- 다른 플레이어의 인벤토리 내용은 어떤 메시지로도 가지 않는다. 월드 아이템 메시지에는 누가 내려놓았는지가 없다.
- 소유자가 접속 중이 아니면 소유자 메시지는 없다(다음 join 스냅샷의 `inventory`가 최신 상태다). join 도중에 일어난 변화는 join 스냅샷에 들어가므로 따로 보내지 않는다.
- 한 메시지에 `max_items_per_message`(기본 32, 프로토콜 상한 `InventoryNetModule.MAX_ITEMS_PER_MESSAGE` = 64)개까지 담고 넘으면 순서대로 여러 메시지로 나눈다. 서버는 보내기 전에 자기 항목을 클라이언트와 같은 검증에 통과시킨다.
- 늦게 접속한 클라이언트: 내려놓인 아이템은 일반 월드 아이템이므로 기존 join 스냅샷(`world_items`, 본인 `inventory`)으로 충분하다. 모듈의 join 조각은 없다.
- 거리 필터가 없다: 접속 중인 모든 클라이언트가 월드 어디에 놓인 아이템이든 받는다(줍기와 같다).

저장: 내려놓기 의도가 승인되면 결과를 보내기 전에 월드 전체를 저장한다(줍기와 같은 "주요 트랜잭션", docs/10 §5). 서버 규칙이 부른 변화는 그 서버 틱의 끝(`server_physics`)에 한 번 저장한다. 예외는 소비 의도(P2-T3)가 일으킨 제거로, 따로 저장하지 않고 다음 저장에 맡긴다(§14.18).

클라이언트 표면(`network.get_module(InventoryNetModule.MODULE_NAME) as InventoryNetModule`):

| API | 계약 |
|---|---|
| `request_drop(item_instance_id: String) -> int` | 요청을 보내고 요청 번호(1부터)를 돌려준다. join 전이거나 클라이언트가 아니면 아무것도 보내지 않고 `InventoryNetModule.NO_REQUEST`(0). 클라이언트에서 미리 판단하지 않는다 |
| `signal drop_result(request_id: int, ok: bool, reason: String)` | 자기 요청의 결과 |
| `signal world_items_added(item_instance_ids: PackedStringArray)` | 월드에 아이템이 놓였다(미러 반영 뒤) |
| `signal inventory_items_removed(item_instance_ids: PackedStringArray)` | 자기 인벤토리에서 빠졌다(미러 반영 뒤) |
| `signal inventory_item_changed(item_instance_id: String)` | 자기 인벤토리의 아이템이 추가되거나 바뀌었다(수량) |
| `rejected_payload_count`, `owner_message_count` | 형식이 틀려 버린 서버 페이로드 수, 받은 소유자 전용 메시지 수(진단) |
| `send_raw_drop_request(request_id, item_instance_id)` | 클라이언트 쪽 검사 없이 그대로 보낸다(테스트 전용) |

미러(`NetworkService.client_state`, `ClientWorldState`에 추가된 것. 권한 없음):

| API | 계약 |
|---|---|
| `apply_world_item_added(entry: Dictionary) -> bool` | 검증 뒤 `world_items[id]`를 추가/교체한다(아는 필드 4개와 `attachments`만 보관). 형식이 틀리면 false이고 바뀌지 않는다 |
| `static is_valid_world_item(entry: Variant) -> bool` | 위 표의 월드 아이템 형식 검사 |
| `apply_inventory_item_removed(item_instance_id: String) -> bool` | `inventory`에서 그 항목을 지운다. 없으면 false이고 바뀌지 않는다 |
| `get_inventory_item(item_instance_id: String) -> Dictionary` | 미러의 인벤토리 항목(`ItemInstance` 사전)의 사본 또는 `{}` |
| `apply_inventory_item(item)`(기존) | 수량이 바뀐 항목의 교체에도 쓴다 |

- 서버 전용 RPC를 클라이언트가 보내는 경우: 결과·복제 RPC 4개는 `@rpc("authority")`라 엔진이 서버 아닌 발신자를 거부하고, 핸들러도 `network.is_from_server()`를 다시 확인한다. 요청 RPC 핸들러는 서버가 아니면 아무것도 하지 않는다.
- 알려진 한계: 서버 코드가 `ServerWorld.try_pickup`을 직접 부르면(줍기 RPC를 거치지 않으면) 복제되지 않는다. 줍기 복제는 동결된 `NetworkService`의 RPC 핸들러 안에만 있기 때문이다. 아이템을 인벤토리에 바로 만들어 주는 트랜잭션(지급)도 아직 없다(docs/15 P2-119).
- 클라이언트 표시(`scripts/presentation/**`)는 이 티켓에서 바꾸지 않았다. 내려놓기 입력은 없다. 인벤토리 요약 HUD는 P2-T3에서 생겼다(§14.18).
- 테스트: `tests/unit/inventory_transactions_test.gd`(트랜잭션 3개의 성공·실패·원자성, 시그널, ID 미재사용, `ServerWorld` 래퍼와 저장 문서 왕복, 미러 메서드), `tests/integration/inventory_net_test.gd`(서버 1 + 클라이언트 2~3, 실제 ENet: 줍기 → 내려놓기 → 다른 플레이어가 줍기와 총수 보존, 한 번의 서버 poll 안에서 처리되는 내려놓기·줍기·중복 내려놓기, 조작된 요청과 거부 카운터, join 전 요청, 빈도 초과, 죽은 플레이어, 클라이언트가 보낸 서버 전용 RPC, 서버가 보낸 형식 오류 페이로드, 늦은 접속, 서버 직접 호출의 제거·전부 내려놓기와 메시지 분할·소유자 한정, 저장 → 서버 재시작 → 재접속, 기본 설정·조립·RPC 설정).

### 14.18 먹기·마시기(P2-T3, docs/00 ADR-010)

플레이어가 들고 있는 음식·물 아이템 한 단위를 소비하면 서버가 그 플레이어의 허기·갈증을 낮춘다. 임시 가정은 docs/15 §11 P2-120~P2-125.

P2-T6부터 `ItemConsumption`은 아이템 정의의 사용 효과 전부를 적용하는 일반 규칙이다(§14.21: 지혈 효과, 사유 `not_bleeding`, 이벤트 필드 `bleeding_stopped_wound_ids`. §14.22: 치료 효과, 사유 `not_infected`·`too_late`, 이벤트 필드 `infection_cured_from`). 이 절의 먹기·마시기 규칙·검증·저장은 그대로이고, 아래 "클라이언트 표시"의 소비 키 하나는 종류별 키(음식 F, 물 G, 붕대 B, 치료제 V)로 바뀌었다(§14.21·§14.22가 우선).

구성: `ItemDefinition`(소비 효과 필드), `SurvivalService.reduce_needs`(욕구를 낮추는 서버 전용 API), `ItemConsumption`(아이템 제거와 욕구 감소를 하나로 묶는 서버 규칙, `scripts/domain/survival/item_consumption.gd`), `InventoryNetModule`(소비 의도 RPC와 결과 응답 추가, §14.17), `DevWorldSeed`(수량 필드), 개발용 아이템 정의 2개, 클라이언트 소비 키와 인벤토리 HUD. `network_service.gd`는 수정하지 않았다.

**프로토콜 변경 있음**: RPC 2개(`_rpc_request_consume`, `_rpc_consume_result`)가 새로 생겨 `BuildInfo.PROTOCOL_VERSION`을 5로 올렸다. join 스냅샷 형식은 그대로다.

#### 데이터

- `ItemDefinition.consume_hunger_reduction`, `consume_thirst_reduction`: 한 단위를 소비했을 때 줄어드는 허기·갈증(`SurvivalSettings.need_max`와 같은 단위, 0 이상의 유한값). 둘 다 0이면 소비할 수 없는 아이템이다(`is_consumable()`). 정적 Resource이며 저장 데이터에는 들어가지 않는다(docs/02 §4.2, ADR-005).
- 개발용 정의: `dev_food_ration`(허기 −40, 최대 스택 5), `dev_water_bottle`(갈증 −50, 최대 스택 5). `resources/definitions/items/`.
- 개발용 월드(`data/tuning/dev_world_seed.tres`): 새 월드에 `dev_test_item` 1개(6, 0, 0), `dev_food_ration` 3개 묶음 2개((2, 0, 2), (2, 0, −2)), `dev_water_bottle` 3개 묶음 2개((−2, 0, 2), (−2, 0, −2)), `dev_melee_pipe` 1개(0, 0, 3)를 놓는다. `DevWorldSeed.item_quantities`가 묶음 수량이다(비어 있으면 모두 1, 아니면 아이템 수와 같은 길이·각 1 이상. 정의의 최대 스택을 넘으면 월드 생성이 실패한다).

#### 서버 규칙

`SurvivalService`(§14.6에 추가):

| API | 계약 |
|---|---|
| `reduce_needs(player_id, hunger_amount, thirst_amount, source_id) -> ActionResult` | 허기·갈증을 그만큼 낮춘다(0 미만으로 내려가지 않음, 피로는 건드리지 않음). 성공 이벤트 `{event_type: "player_needs_reduced", player_id, source_id, hunger_reduced, thirst_reduced(실제로 줄어든 양), hunger_after, thirst_after, world_time}`를 돌려주고 이벤트 큐와 로그에 남긴다. 범주가 바뀐 욕구마다 기존 `need_category_changed`가 뒤따른다. 실패 사유: `bad_need_amount`(유한값이 아니거나 음수, 또는 둘 다 0), `unknown_player`, `player_dead`. 실패하면 아무것도 바뀌지 않는다 |
| `check_reduce_needs(player_id, hunger_amount, thirst_amount) -> String` | 같은 인자의 `reduce_needs`가 지금 성공하면 `""`, 아니면 그 실패 사유. 상태를 바꾸지 않는다(다른 변경과 함께 확정해야 하는 호출자의 사전 검사) |

`ItemConsumption.try_consume(world, player_id, item_instance_id) -> ActionResult`(정적 함수, 상태 없음, 네트워크 없음):

- 검사 순서(먼저 걸린 것 하나): `not_online` → `consumption_unavailable`(월드에 생존 시스템이 없음) → `unknown_player`/`player_dead` → `unknown_item` → `item_not_in_inventory`(그 플레이어의 인벤토리에 들어 있지 않음: 월드에 있거나 남의 것) → `not_consumable` → `bad_need_amount`. 소유 검사가 정의 검사보다 앞이라, 자기 것이 아닌 아이템에 대해서는 종류를 알 수 없다.
- 원자성: 두 쪽의 조건을 전부 검사한 뒤에만 확정한다. 확정은 `ServerWorld.remove_player_item(player_id, item_instance_id, 1)`(§14.17 트랜잭션, `InventoryNet`이 복제) 다음 `SurvivalService.reduce_needs`다. 거부된 요청은 아이템도 욕구도 바꾸지 않는다. 사전 검사와 실제 호출이 같은 조건을 쓰고 그 사이에 다른 코드가 실행되지 않으므로 한쪽만 반영되는 경로가 없다(단위 테스트로 거부 경우마다 양쪽이 그대로임을 확인).
- 효과의 크기는 서버의 아이템 정의에서만 온다. 한 번에 한 단위(`ItemConsumption.CONSUMED_QUANTITY`)다.
- 성공 이벤트: `{event_type: "item_consumed", player_id, item_instance_id, definition_id, remaining_quantity(0 = 인스턴스 삭제됨), hunger_reduced, thirst_reduced, world_time}`. 반환값과 로그로만 쓰이고 복제되지 않는다.

#### 네트워크 메시지(`InventoryNetModule`에 추가)

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_consume(request_id: int, item_instance_id: String)` | 0 reliable | 아래 "요청 검증" |
| S→요청자 | `_rpc_consume_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |

요청: 클라이언트는 의도만 보낸다(자신이 붙인 요청 번호와 아이템 인스턴스 ID). 대상 플레이어·수량·효과 인자는 없다. 행위자는 보낸 peer의 플레이어다. 인자를 더 붙인 호출은 엔진이 거부한다(테스트로 고정). P2-T12에서 이 모듈에 "다른 플레이어에게 사용" 의도(`_rpc_request_use_on`, 대상 플레이어 ID 인자 하나 추가)와 그 결과, 치료 알림 RPC가 추가됐다(§14.27). 이 소비 의도는 바뀌지 않았다.

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 바뀌지 않고 `rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드(카운터) | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`가 int가 아니거나 `item_instance_id`가 String이 아님 | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_item_id` | ID가 비었거나 64자 초과 | 보냄 |
| 5 | `rate_limited` | peer별 토큰 버킷(`InventoryNetSettings.consume_intent_rate_per_sec`/`consume_intent_burst`, 기본 4/s·버스트 4. 내려놓기 버킷과 별개) 초과. 형식이 틀린 요청은 토큰을 쓰지 않는다 | 보냄 |
| 6 | `ItemConsumption`의 사유(`player_dead`, `item_not_in_inventory`, `unknown_item`, `not_consumable` 등) | 규칙이 거부 | 보냄. 단 `unknown_item`은 요청자에게 `item_not_in_inventory`로 알린다(§14.17 `public_reason`) |

- 1~5와 `consumption_unavailable`은 `reject_intent`(횟수 + 경고 로그), 나머지 6은 `count_rejection`(횟수만)이다.
- 결과는 요청자에게만 간다. 승인되면 `(request_id, true, "")`.
- 복제: 인벤토리 변화는 §14.17의 기존 경로로 소유자에게만 간다(수량이 남으면 `_rpc_inventory_item_changed`, 0이 되면 `_rpc_inventory_items_removed`). 같은 채널이라 그 메시지가 결과보다 먼저 도착한다. 욕구 변화는 §14.14의 본인 생존 경로로 간다: 범주가 바뀌면 다음 서버 틱의 `need_category_changed` 이벤트로, 그 밖에는 본인 스냅샷(2Hz, 범주만)으로. 그래서 본인 미러의 욕구 범주는 결과보다 한 틱쯤 늦게 바뀔 수 있다. `player_needs_reduced`와 `item_consumed`는 어떤 클라이언트에도 보내지 않는다.
- 정보 공개(ADR-009): 다른 플레이어는 누가 무엇을 먹었는지, 누구의 욕구가 어떤지 어떤 메시지로도 받지 않는다(테스트: 다른 클라이언트의 결과·인벤토리 메시지·생존 이벤트가 0개).

저장: 승인된 소비는 그것만으로 저장하지 않는다(`InventoryNetSettings.save_after_consume` 기본 false). 다음에 일어나는 저장(60초 자동 저장, 플레이어 퇴장, 서버 종료, 줍기·내려놓기)에 함께 들어간다. 저장은 항상 월드 전체(아이템과 플레이어 상태)를 한 번에 쓰므로, 서버가 비정상 종료하면 마지막 저장 뒤의 소비는 "아이템도 돌아오고 욕구도 돌아온" 상태로 복구된다(한쪽만 반영된 저장은 없다). 잃을 수 있는 범위는 마지막 저장 이후의 소비, 기본 설정에서 최대 60초 분량이다. `save_after_consume`을 켜면 내려놓기처럼 결과를 보내기 전에 저장한다. `ServerWorld.remove_player_item`을 서버 규칙이 직접 부른 경우의 "그 틱 끝에 저장"(§14.17)은 그대로다.

클라이언트 표면(`InventoryNetModule`): `request_consume(item_instance_id) -> int`(요청 번호, 1부터. join 전이면 `NO_REQUEST`), `signal consume_result(request_id, ok, reason)`, `send_raw_consume_request(request_id, item_instance_id)`(테스트 전용).

클라이언트 표시(`scripts/presentation/`): 소비 키(`ClientPresentationSettings.consume_key`, 기본 F)를 누르면 `ConsumeIntentPolicy.first_consumable_item_id`가 인벤토리 미러에서 첫 소비 가능 아이템(미러 순서, 정적 아이템 카탈로그로 판단)을 골라 그 ID만 `request_consume`으로 보낸다. 없으면 보내지 않고 안내 문구만 띄운다. 요청 사이 최소 간격(`consume_min_interval_sec`)은 공격 입력과 같은 로컬 flood guard(`AttackIntentPolicy`)다. HUD에 인벤토리 요약(`ClientPresentationFormatter.build_inventory_lines`: 묶음 수, 종류별 이름·합계 수량, 설정된 줄 수까지)과 마지막 소비 결과(승인 또는 서버 사유 코드, 설정 시간 동안)를 표시한다. 월드에 놓인 아이템은 여전히 화면에 그려지지 않는다.

테스트: `tests/unit/item_consumption_test.gd`(욕구 감소·하한·사망자와 잘못된 양 거부, 소비의 성공·수량 감소·삭제, 거부 경우마다 아이템과 욕구가 그대로임, 생존 시스템 없는 월드, 정의 데이터, 기본 개발용 월드, seed 수량, 저장 → 재생성 → 로드), `tests/integration/consume_net_test.gd`(서버 1 + 클라이언트 2, 실제 ENet: 주워서 먹고 마시면 서버와 본인 미러의 욕구 범주·인벤토리가 일치하고 다른 클라이언트는 아무것도 받지 않음, 조작된 요청 13종, join 전 요청, 빈도 초과와 버킷 분리, 죽은 플레이어, 클라이언트가 보낸 결과 RPC, 소비 저장 방침과 재시작, 즉시 저장 설정, 설정·검증 규칙), `tests/unit/client_presentation_test.gd`(첫 소비 가능 아이템 선택, 인벤토리 요약, 결과 문구, 소비 키 등록·설정 검증).

#### 14.18.1 음식·음료 다양화(F-1, 2026-11-23)

계획: `notes/feature-plan-2026-11-20.md` F-1과 "목록" 절(사용자 답 음식·음료 "그대로"). 임시 수치는 docs/15 §21 F1-001~F1-008. 조리 과정(F-8), 부패(F-14), 농사(F-7)는 이 절 범위가 아니다. 날음식 하나를 모닥불에 굽는 것은 §15.5.1.

- **데이터**: `ItemDefinition`에 먹기 효과 필드 5개를 더했다. `consume_fatigue_reduction`(피로 감소), `consume_health_restore`(체력 소량 회복), `consume_sickness_chance`(0~1, 탈 확률), `consume_mood_change`·`consume_causes_hand_tremor`(데이터만, 적용 안 함). `lowers_needs()`는 이제 허기·갈증·피로 중 하나라도 낮추면 참이다. 체력·탈·기분·손떨림은 먹기 효과의 일부라, 욕구를 하나도 낮추지 않는 정의에 있으면 `validate()`가 거부한다.
- **아이템 28종**(`resources/definitions/items/`): 통조림(콩·참치·과일), 라면, 과자, 초콜릿, 빵, 쌀, 밀가루, 생고기, 생선, 달걀, 감자, 채소, 과일, 조리된 결과(구운 고기·구운 생선·삶은 달걀·구운 감자·끓인 물, 조리 과정 없이 아이템만), 더러운 물, 주스, 탄산음료, 커피, 차, 우유, 에너지 음료, 술. 생수는 기존 `dev_water_bottle`("생수")을 그대로 쓴다.
- **서버 규칙**: `SurvivalService.consume_food(player_id, hunger, thirst, fatigue, health, sickness_chance, source_id)`와 사전 검사 `check_consume_food(...)`. 허기·갈증·피로를 낮추고(0 아래로 안 감) 체력을 더한 뒤(최대 체력 위로 안 감), 탈 확률이 0보다 크면 그 플레이어의 저장되는 생존 RNG(`PlayerVitals.rng`, 감염 판정과 같은 것)로 `randf()`를 한 번 굴린다. 확률 0이면 굴리지 않아 RNG 상태가 그대로다(기존 감염 판정 순서가 바뀌지 않음). 탈이 나면 그 자리에서 체력 `SurvivalSettings.food_sickness_health_loss`(기본 8)를 잃고(단 `food_sickness_min_health` 기본 1 아래로는 안 내려감: 음식으로는 죽지 않는다) 갈증이 `food_sickness_thirst_gain`(기본 15) 오른다. **지속되는 질병 상태는 아직 없다**(질병 시스템이 생기면 이 자리를 바꾼다). 이벤트 `player_needs_reduced`에 `fatigue_reduced`, `health_restored`, `fatigue_after`, `health_after`, `sickness_chance`, `sick`, `sickness_health_lost`, `sickness_thirst_added`가 더해졌다. `reduce_needs`/`check_reduce_needs`는 그대로 있고 `consume_food`를 피로·체력·탈 0으로 부른다.
- **`ItemConsumption`**: 먹기 효과에 `consume_food`를 쓴다. 성공 이벤트(`item_consumed`, `item_used_on_player`)에 `fatigue_reduced`, `health_restored`, `sick`, `sickness_health_lost`, `sickness_thirst_added`가 더해졌다. 다른 플레이어에게 먹이면 탈 판정은 먹은 쪽(대상)의 RNG로 한다. 검사 순서·거부 사유는 그대로다.
- **루팅 표**: `dev_house`(부엌 음식·음료 고루, 생고기·생선은 드묾), `dev_store`(통조림·과자·음료 많음, 에너지 음료·술 드묾, 날것 없음), `dev_warehouse`(통조림·쌀·밀가루·더러운 물, 에너지 음료·술 드묾), `dev_clinic`(주스·차·초콜릿 조금)에 넣었다. 굴림 횟수와 "없음" 가중치는 그대로다. 조리 결과와 끓인 물은 루팅에 없다(모닥불에서 굽거나 만들어 얻는다, §14.33). 생고기·달걀은 F-8에서 더 흔해졌고, 더러운 물은 주전자와 함께 집에도 들어갔다.
- **네트워크·저장**: 바뀌지 않았다. 체력·욕구 변화는 기존 소유자 스냅샷으로 간다. 탈이 났다는 사실은 따로 복제되지 않는다(클라이언트는 체력·갈증 변화만 본다). RNG 상태는 이미 생존 fragment에 저장된다.
- **클라이언트**: 종류별 사용 키(`ConsumeIntentPolicy`)는 그대로다. 허기를 낮추면 음식 키(F), 갈증을 낮추면 물 키(G)가 고르므로 커피·술 등은 물 키로, 날고기는 음식 키로 쓰인다. 무엇을 먼저 고를지 고르는 화면은 없다(미러 순서의 첫 항목).
- **테스트**: `tests/unit/food_drink_consumption_test.gd`.

### 14.19 영구 사망(P2-T4, docs/00 ADR-007)

캐릭터가 죽으면 그 캐릭터는 끝난다. 소지품은 죽은 자리의 월드에 남고, 플레이어는 설정된 대기 시간 뒤 새 캐릭터로 시작한다. Phase 2의 개발용 리스폰(인벤토리 유지, §14.6의 B3 서술)을 대체하며 이 절이 §14.6보다 우선한다. 임시 가정은 docs/15 §11.2 P2-126~P2-131. P2-T9부터 전용 서버에서는 "대기 시간 뒤 저절로 새 캐릭터가 시작한다"가 "대기 시간 뒤 플레이어가 새 캐릭터를 만들면 시작한다"로 바뀌었고 그 부분은 §14.24가 우선한다. 이 절의 자동 시작은 캐릭터 생성이 필요 없는 조립(테스트·도구의 호환 기본값)에 그대로 적용된다.

구성: `SurvivalService`(사망 시 소지품 내려놓기, 새 캐릭터 시작), `ServerWorld.start_new_character`·`player_action_block_reason`, `ServerSystem.on_registered`·`player_action_block_reason`(새 훅 2개), `PlayerState.character_generation`(플레이어 파일 스키마 v3), `SurvivalNetModule`/`ClientSurvivalState`(본인 스냅샷에 세대 번호), HUD. `network_service.gd`는 수정하지 않았다. 새 RPC는 없다. 본인 스냅샷과 접속 조각의 형식이 바뀌었고(아래), 프로토콜 버전은 P2-T3에서 올린 5를 그대로 쓴다(같은 브랜치에서 한 번만 올림).

#### 사망 순간

`SurvivalService._mark_dead`(전투 피해 `apply_damage`, 생존 규칙의 시간 피해, 감염 좀비화 모두 이 한 곳을 지난다)가 순서대로 한다: 체력 0과 사망 시각(달력·행동) 기록 → 아직 내보내지 않은 시간 피해 이벤트 → **소지품 전부를 그 플레이어의 서버 위치에 내려놓기**(`ServerWorld.drop_all_player_items`, §14.17의 `drop_all_items` 트랜잭션 한 번) → `player_died` 이벤트 → 다른 시스템용 시그널 `player_died`(P2-T5, §14.20).

- 내려놓는 시점은 **사망 즉시**다(새 캐릭터가 시작될 때가 아니다). 이유: (1) 대기 시간 동안에도 다른 플레이어가 그 자리의 아이템을 보고 주울 수 있다. (2) "죽은 캐릭터는 아무것도 들고 있지 않다"가 사망 순간부터 성립하므로, 죽은 채 접속을 끊거나 서버가 저장·재시작되어도 소지품이 두 번 떨어지거나 사라질 중간 상태가 없다.
- 위치는 `clamp_to_world(플레이어 위치)`, 셀은 그 위치의 셀(`ServerWorld.cell_id_at`, §14.17과 같다. P3-1 전에는 `DevWorldSeed.DEV_CELL_ID`였다). 한 점에 겹쳐 놓인다. 묶음은 나뉘지 않고, 아이템 수는 보존된다(생성·삭제 없음).
- 복제와 저장은 `InventoryNet`이 한다(§14.17): 트랜잭션이 확정되는 자리에서 소유자에게 `_rpc_inventory_items_removed`, 이어서 모든 peer에게 `_rpc_world_items_added`를 보내고, 그 서버 틱 끝에 월드를 저장한다. 생존 이벤트(`player_wounded`, `player_died`)는 그 틱의 `server_physics`에서 나가므로 클라이언트는 "인벤토리 비워짐 → 월드 아이템 → 사망" 순서로 받는다. 빈손으로 죽으면 트랜잭션이 없어 그 틱에 저장되지 않는다(사망 상태는 다음 저장에 들어간다).
- 오프라인 플레이어가 서버 규칙으로 죽어도(`apply_damage`는 접속 여부를 보지 않는다) 똑같이 내려놓는다.
- `apply_damage`에는 월드 인자가 없으므로 `SurvivalService`는 등록될 때(`ServerSystem.on_registered(world)`, `ServerWorld.register_system`이 호출) 월드의 **약한 참조**를 보관한다(월드가 시스템을 소유하므로 강한 참조는 순환이 된다). 월드에 등록되지 않은 채 쓰이면 내려놓지 못하고 오류 로그를 남기며, 그 경우에도 아래 "새 캐릭터 시작"이 한 번 더 내려놓는다.

#### 죽어 있는 동안

- 죽은 캐릭터는 아이템을 줍거나 내려놓을 수 없다. `ServerSystem.player_action_block_reason(player_id) -> String`(기본 `""`)을 `SurvivalService`가 구현해 죽은 플레이어에게 `player_dead`를 돌려주고, `ServerWorld.try_pickup`/`try_drop_item`이 모든 시스템에 물어 첫 사유로 거부한다(`ServerWorld.player_action_block_reason`). 그래서 줍기 RPC의 결과 사유에 `player_dead`가 추가됐다(Phase 1 줍기 계약의 확장. `network_service.gd`는 그대로이고 `try_pickup`의 반환 사유를 그대로 전한다). 소비 의도는 `ItemConsumption`이, 내려놓기 의도는 `InventoryNetModule`이 먼저 같은 사유로 거부한다(§14.17, §14.18). 서버 규칙용 래퍼(`drop_all_player_items`, `remove_player_item`)는 이 검사를 하지 않는다.
- 이동 배율 0, 욕구·피해·회복 정지(§14.6)는 그대로다. 위치는 죽은 자리에 남는다.
- 대기 시간은 `SurvivalSettings.respawn_delay_sec`(행동 시간, 기본 10초)이고 기한은 `died_at_action_time + respawn_delay_sec`다(§14.16). 시간 규칙은 접속 중인 플레이어에게만 돌므로, 죽은 채 접속을 끊으면 아무 일도 일어나지 않고 기한이 지난 뒤 다시 접속하면 접속 직후 첫 서버 틱에 새 캐릭터가 시작된다(접속 스냅샷에는 아직 죽은 상태로 들어간다).

#### 새 캐릭터 시작

`SurvivalService._start_new_character`가 `ServerWorld.start_new_character(player_id) -> ActionResult`를 부른 뒤 생존 상태를 초기화한다.

| 단계 | 내용 |
|---|---|
| `ServerWorld.start_new_character` | (1) 아직 들고 있는 것이 있으면 지금 위치(죽은 자리)에 전부 내려놓는다. 보통은 없다. P2-T4 이전 규칙으로 저장된 "소지품을 든 죽은 플레이어"와 내려놓기가 실패한 경우를 위한 안전망이며, 그래서 새 캐릭터는 항상 빈 인벤토리로 시작한다. (2) 위치를 `clamp_to_world(GameplaySettings.player_spawn_position)`으로, (3) 이전 이동 입력을 버리고, (4) `PlayerState.character_generation`을 1 올린다. 성공 이벤트 `{event_type: "character_started", player_id, character_generation, position: [x, y, z], dropped_item_instance_ids}`. 실패: `unknown_player`, 내려놓기 실패 사유(아무것도 바뀌지 않음). 예전의 `respawn_player_at_spawn`을 대체한다 |
| 생존 상태 | 체력·스태미나 최대, 허기·갈증·피로는 `respawn_hunger`/`respawn_thirst`/`respawn_fatigue`(기본 0), 상처 전부 제거, 감염 없음, 사망 시각 해제. 플레이어별 감염 RNG는 이어진다 |
| 이벤트 | `player_respawned`(이름과 복제 형식은 그대로, §14.14) + 서버 쪽 필드 `character_generation`. 이 필드는 복제 DTO에 없다(허용 목록 방식이라 타인·본인 이벤트 어느 쪽에도 나가지 않는다) |

- 시작 소지품은 없다(아이템을 인벤토리에 바로 만들어 주는 트랜잭션이 없다, docs/15 P2-119).
- 새 캐릭터 시작은 그것만으로 저장하지 않는다. 다음 저장에 들어간다. 그 전에 서버가 비정상 종료하면 "죽은 상태"로 복구되고 남은 대기 시간 뒤 같은 세대 번호로 다시 시작한다(소지품은 사망 때 이미 월드에 저장됐다).

#### 캐릭터 식별

- `player_id`는 접속 신원이고 죽어도 바뀌지 않는다. 인벤토리 컨테이너(`inventory_id`)도 그대로 쓴다.
- `PlayerState.character_generation`(정수, 첫 캐릭터 1, 새 캐릭터마다 +1)이 "그 플레이어의 몇 번째 캐릭터인지"다. `(player_id, character_generation)`이 캐릭터 하나를 가리킨다. 이후 NPC 관계 등이 캐릭터 단위로 붙을 수 있게 하는 최소 장치이며 임시안이다(docs/15 P2-128).
- 저장: players/<id>.json 스키마 v3이 `character_generation`을 추가한다. v2 → v3 마이그레이션은 1을 넣는다(`SaveMigrations.player_v2_to_v3`). 현재 스키마 문서에 이 값이 없거나 1 미만·정수가 아니면 그 플레이어 문서는 거부된다.
- 복제: 본인 스냅샷(§14.14의 owner snapshot)에 `character_generation: int ≥ 1`이 추가됐고 접속 조각과 본인 스냅샷의 `schema_version`이 2가 됐다. 이 값이 없거나 형식이 틀린 스냅샷은 클라이언트가 통째로 버린다. `ClientSurvivalState.character_generation() -> int`(아직 받은 것이 없으면 0). 다른 플레이어에게는 보내지 않는다: 다른 클라이언트는 기존대로 `player_died`(원인 없음)와 `player_respawned`(위치)만 받는다.

#### 저장과 이전 저장

- 사망 대기 중 저장 → 재시작: 죽은 플레이어(체력 0, 사망 시각), 빈 인벤토리, 월드에 놓인 소지품, 세대 번호가 그대로 복구되고, 다시 접속하면 남은 대기 시간이 흐른 뒤 새 캐릭터가 시작된다(행동 시각 기한, §14.16).
- P2-T4 이전 저장의 죽은 플레이어(인벤토리를 들고 있음): 그대로 로드되고, 접속 뒤 새 캐릭터가 시작될 때 소지품이 그 자리에 한 번 떨어진다.
- 결함 수정(P2-T1 보고의 추정 결함, 실제 결함으로 확인): 생존 fragment v1(B3 이전)에는 사망 시각이 없다. 그런 죽은 플레이어를 로드한 뒤 그 플레이어가 한 번도 접속하지 않은 채 월드를 다시 저장하면 "체력 0 + 사망 시각 없음"인 현재 버전 fragment가 쓰였고, 다음 로드가 `health/death timestamp mismatch`로 월드 복구를 거부했다. `SurvivalService.restore_player_fragment`가 사망 시각 없는 죽은 플레이어에게 복구된 달력 시각을 넣도록 고쳤다(행동 사망 시각은 비워 두어 대기 시간은 다음 접속 순간부터 센다, §14.16과 같다). 재현 테스트: `permanent_death_test.gd::test_a_dead_player_of_a_v1_fragment_can_be_saved_again_before_logging_in`.

클라이언트 표시: 생존 HUD 첫 줄에 "캐릭터 #N"(본인 미러가 세대 번호를 받은 뒤에만), 사망 안내 문구를 "캐릭터가 끝났고 새 캐릭터로 시작한다"는 내용으로 바꿨다(`ClientPresentationSettings.death_message`).

테스트: `tests/unit/permanent_death_test.gd`(사망 즉시 소지품이 죽은 위치에·총수 보존·한 트랜잭션, 생존 규칙 사망과 오프라인 사망, 월드 경계, 새 캐릭터의 위치·빈 인벤토리·초기 상태·세대 증가·이벤트, 죽은 캐릭터의 줍기·내려놓기 거부와 다른 플레이어의 줍기, 사망 중 퇴장·재접속, 사망 대기 중 저장 → 재시작, 이전 규칙 저장, 세대 번호 저장·마이그레이션·검증, v1 fragment 결함, 본인 미러의 세대 번호), `tests/integration/permanent_death_net_test.gd`(서버 1 + 클라이언트 2, 실제 ENet: 사망 → 두 클라이언트가 같은 위치의 월드 아이템을 봄·소유자만 인벤토리 메시지를 받음·죽은 플레이어의 줍기 거부 → 새 캐릭터(본인만 세대 2를 앎) → 다른 플레이어와 새 캐릭터가 각각 줍기, 사망 중 퇴장 → 재접속, 사망 상태 저장 → 서버 재시작 → 재접속), `tests/unit/client_presentation_test.gd`(HUD 세대 줄과 사망 안내).

### 14.20 감염 사망 자리의 좀비(P2-T5, docs/00 ADR-008)

감염으로 죽은 플레이어의 자리에 좀비가 하나 생긴다. 좀비를 만들지 않던 임시안(§14.6의 B4 서술, docs/15 P2-8)을 대체한다. 임시 가정은 docs/15 §11.3 P2-132~P2-136.

구성: `SurvivalService`(시그널 `player_died`, 정적 함수 `is_infection_death`), `ZombieService.on_player_died`(규칙 판단과 생성), `ZombieSettings.player_death_zombie_rule`, `ServerComposition.create_world`(둘을 연결). 4a에서 저장과 프로토콜 29에 선택 필드 `look`을 추가했다. 새 RPC는 없다. `network_service.gd`는 수정하지 않았다.

#### 결합 방식

- `SurvivalService`는 좀비 시스템을 모른다. 사망을 알리는 시그널만 낸다: `signal player_died(world: ServerWorld, player_id: String, cause: String, infection_stage: InfectionState.Stage)`. 모든 사망 경로가 지나는 `_mark_dead`에서, 소지품을 내려놓고(§14.19) `player_died` 이벤트를 큐에 넣은 직후, 사망마다 한 번, 동기적으로 낸다. `cause`는 그 이벤트의 원인 문자열, `infection_stage`는 사망 순간의 단계(`NONE` = 비감염), `world`는 그 시스템이 등록된 월드다(플레이어 위치는 아직 죽은 자리). 월드에 등록되지 않은 시스템은 내지 않는다.
- `ServerComposition.create_world`가 `survival.player_died.connect(zombies.on_player_died)`로 잇는다(조립의 유일한 장소, §14.5). 월드가 두 시스템을 소유하고 연결은 어느 쪽도 참조로 붙잡지 않는다. 좀비 시스템이 없는 월드에서는 아무도 듣지 않을 뿐이다.
- 좀비 쪽이 읽는 것은 원인 문자열과 감염 단계뿐이다(`ZombieService`는 이미 `SurvivalService`의 피해·감염 API를 쓰고 있어 새 의존 방향이 생기지 않는다).

#### 규칙

`ZombieService.on_player_died(world, player_id, cause, infection_stage)`가 `ZombieSettings.player_death_zombie_rule`에 따라 판단한다.

| 값(`ZombieSettings.PlayerDeathZombieRule`) | 좀비가 생기는 사망 |
|---|---|
| `NEVER`(0) | 없음 |
| `INFECTION_DEATH`(1) | 감염이 사망 원인인 경우: `SurvivalService.is_infection_death(cause)`가 참. 말기가 끝나 `ZOMBIFIED`가 된 사망(원인 `infection`)과, 감염 단계의 체력 감소로 죽은 사망(원인 `infection`, 또는 출혈·굶주림·탈수와 함께 죽어 원인이 `..._infection`으로 끝나는 경우)이다 |
| `INFECTED_AT_DEATH`(2, 기본: 사용자 결정 2026-11-15, docs/00 ADR-011) | 위에 더해, 감염된 상태(단계가 `NONE`이 아님)에서 일어난 모든 사망(전투 피해 포함) |

- 기본 규칙에서는 감염된 플레이어가 다른 원인으로 죽어도 좀비가 생긴다. 비감염 상태에서 물려 그 자리에서 죽으면 생기지 않는다(치명타에는 감염 판정이 적용되지 않는다, §14.9).
- 생성은 `spawn_zombie(world, 플레이어 위치, 플레이어 yaw, look)`을 쓴다. 사망 시점의 `character.appearance`를 복사하고 `PersonOutfit.pick(player_id, "")`의 결과만 넣는다. 같은 틱의 지연 생성과 이후 재생성에도 사망한 세대의 모습이 유지된다. 일반 좀비와 같은 ID 계열·체력·AI·수치이고 상태는 `rising`으로 시작해 `idle`이 되며(§14.9), 배회 기준점은 죽은 자리다.
- 상한: 좀비 수가 `max_active_zombies`(시체 포함)에 이르렀으면 생성하지 않는다. `spawn_zombie`가 `zombie_limit`로 거부하고, 경고 로그(`player zombie not spawned`, `player_id`, 사유)와 `skipped_player_zombie_count`를 남긴다. 나중에 자리가 나도 다시 시도하지 않는다. 플레이어의 사망 처리 자체는 영향받지 않는다.
- 시점(zombie-rise, 2026-12-21, 사용자 결정 “그렇게해”): 죽고 `ZombieSettings.player_rise_delay_sec`(docs/15 ZR-01, 행동 시간 4.8초: 쓰러짐 1.8초 + 누워 있기 3.0초)가 지나면 그 자리에 좀비가 생긴다. 요청 `{player_id, character_generation, position, yaw, look, rise_at}`은 `_pending_player_zombies`에서 기다리고, 좀비 시스템의 `step`이 끝날 때 때가 된 것만 생성한다(처리 중인 좀비 집합을 바꾸지 않기 위해서다). 값이 0이면 예전처럼 사망과 같은 틱이다. NPC의 시체 시간(`NpcHealthSettings.rise_delay_world_sec`)은 따로이고 바뀌지 않았다.
- 누워 있는 동안: 행동 시간이므로 시계가 멈추면 같이 멈춘다. 죽은 자리의 셀이 ACTIVE일 때만 일어나고, 셀이 메모리에서 나가면 요청도 시체 보관함과 함께 셀 문서로 나갔다가 함께 돌아온다. 플레이어가 나가거나 다음 캐릭터를 시작해도 그대로 일어난다. `player_zombie_spawned(player_id, character_generation, zombie_id)`의 세대로 시체 보관함과 `body_risen`을 고르므로, 새 캐릭터의 상태와 소지품은 건드리지 않는다. 그 사이 시체에서 꺼낸 것은 꺼낸 사람의 것이고, 꺼낸 옷은 좀비의 모습에서도 빠진다(`set_risen_detail`). 끝날 때 상한이면 시체는 안의 것과 함께 보통 시체로 남는다.
- 진단: `ZombieService.player_zombie_count`, `skipped_player_zombie_count`(서버 시작 후 누계, 저장하지 않음).
- 새 캐릭터(§14.19)는 감염이 없는 상태로 시작하므로 같은 사망이 좀비를 두 번 만들지 않는다. 죽은 채 저장된 플레이어를 다시 로드하거나 그 플레이어가 다시 접속해도 사망이 다시 일어나지 않는다.

#### 복제와 저장

- §14.12의 신뢰 채널에서 생성·관심 영역 진입·접속 때 외모를 보낸다. 이후 위치와 상태를 보내는 행에는 싣지 않는다.
- ADR-009에 따라 **외모는 보인다, 이름은 숨긴다**. 얼굴과 옷으로 알아볼 수 있다. 생전 이름·`player_id`·`npc_id`는 좀비 상태와 전송에서 금지한다. 공개 `player_died`에는 사망 원인이 없다. 생전 인물과 좀비의 연결은 서버 진단 로그에만 명시한다.
- 저장: 월드와 셀의 `systems.zombie`는 스키마 3이다(1은 지닌 것이 없던 때, 2는 `rising`과 `lying`이 없던 때이며 모두 그대로 읽는다). 아직 누워 있는 플레이어가 있으면 `lying` 목록(위 요청 그대로)을 그 셀 문서에 함께 쓴다. 같은 셀 문서에 시체 보관함도 있어 둘은 늘 같이 저장된다. 항목이 잘못되면 문서를 거부하고, 이미 메모리에 있는 같은 플레이어·세대는 건너뛴다. `look`이 없거나 비면 일반 좀비다. 구조가 잘못되면 해당 외모만 버리고 경고한다. 슬롯 변경은 `restore_selection`으로 복구한다(PL-014). 죽은 플레이어가 소지품을 들고 있었으면 그 틱 끝의 저장(§14.19)에 좀비도 함께 들어가고, 빈손이었으면 다음 저장에 들어간다. 그 전에 서버가 비정상 종료하면 플레이어는 감염된 채 살아 있던 마지막 저장으로 돌아가 다시 죽고 좀비도 다시 생긴다(하나).

테스트: `tests/unit/player_zombie_test.gd`(감염 사망 → 그 위치·방향에 좀비 1마리와 이벤트 형식, 새 캐릭터가 좀비를 더 만들지 않음, 전투·감염자의 전투 사망·탈수·출혈은 생성 없음, 원인 문자열 판정, 감염 체력 감소 사망, 규칙 설정 3값과 검증, 상한에서 생략·로그·재시도 없음, 좀비 `step` 안에서 일어난 사망, 좀비 시스템 없는 월드, 저장 → 재생성 → 로드), `tests/integration/player_zombie_net_test.gd`(서버 1 + 클라이언트 2~3, 실제 ENet: 두 클라이언트 미러에 같은 ID의 좀비가 죽은 위치·방향으로 나타남, 같은 이벤트·순번, 이벤트와 미러에 플레이어 ID 없음, 다른 플레이어는 사망 원인을 받지 않음, 새 캐릭터와 감염 아닌 사망은 좀비를 늘리지 않음, 늦은 접속, 저장 → 서버 재시작 → 재접속).

### 14.21 붕대(P2-T6, 사용자 결정 2026-11-15)

플레이어가 들고 있는 붕대 한 단위를 쓰면 서버가 그 플레이어의 출혈 중인 상처를 지혈한다. §14.6의 서버 seam `stop_bleeding`을 아이템과 연결한 것이다. 임시 가정은 docs/15 §12.1 P2-140~P2-145.

구성: `ItemDefinition`(지혈 효과 필드), `SurvivalService`(가장 심한 출혈 상처를 고르는 API 3개), `ItemConsumption`(먹기·마시기 규칙을 "아이템 사용 효과 적용"으로 일반화), 개발용 아이템 정의 `dev_bandage`, 개발용 월드 배치, 클라이언트의 종류별 사용 키와 HUD. `network_service.gd`와 `inventory_net_module.gd`의 코드는 바뀌지 않았다(주석만).

**새 RPC 없음, 메시지 형식 변경 없음.** §14.18의 소비 의도(`_rpc_request_consume(request_id, item_instance_id)`)를 그대로 쓴다. 달라진 것은 서버가 그 아이템으로 하는 일과 결과 사유 코드 하나(`not_bleeding`)뿐이라 P2-T6만으로는 `PROTOCOL_VERSION`을 올리지 않았다(이 브랜치에서는 새 RPC가 생기는 P2-T8에서 한 번 올린다, docs/15 P2-145).

#### 데이터

- `ItemDefinition.treat_bleeding_wound_count`(정수, 0 이상): 한 단위가 지혈하는 출혈 상처 수. 0이면 지혈 효과가 없다(`stops_bleeding()`). `SurvivalSettings.max_wounds_per_player`(기본 64) 이상이면 사실상 "출혈 상처 전부"다. 음수는 정의 검증 오류다.
- `ItemDefinition.is_consumable()`의 뜻이 "사용 효과가 하나라도 있다"로 넓어졌다(먹기·마시기 효과만 묻는 것은 `lowers_needs()`). 효과가 없는 아이템의 사유 코드는 그대로 `not_consumable`이다.
- 개발용 정의 `dev_bandage`: 지혈 1곳, 최대 스택 5. 개발용 월드(`data/tuning/dev_world_seed.tres`)에 3개 묶음 하나를 (0, 0, −3)에 놓는다(§14.18의 목록에 추가).

#### 서버 규칙

`SurvivalService`(§14.6에 추가):

| API | 계약 |
|---|---|
| `bleeding_wound_ids(player_id) -> PackedStringArray` | 살아 있는 플레이어의 출혈 중인 상처 ID, **심한 순서**. 심한 정도 = 그 상처가 초당 깎는 체력 = 종류별 출혈 배율 × severity(§14.6의 출혈 피해식과 같은 값). 같으면 먼저 생긴 상처가 앞이다. 모르는 플레이어·죽은 플레이어는 빈 배열 |
| `check_stop_worst_bleeding(player_id, wound_count) -> String` | 같은 인자의 `stop_worst_bleeding`이 지금 성공하면 `""`, 아니면 그 실패 사유. 상태를 바꾸지 않는다 |
| `stop_worst_bleeding(player_id, wound_count, source_id) -> ActionResult` | 심한 순서로 최대 `wound_count`개의 출혈을 멈춘다(상처마다 기존 `stop_bleeding`을 호출: 상처는 남고 `is_bleeding`만 false가 되며, 상처마다 기존 이벤트 `player_bleeding_stopped`가 큐와 로그에 남는다). 성공 이벤트 `{event_type: "player_bleeding_treated", player_id, source_id, wound_ids: [String](심한 순서), remaining_bleeding_wounds: int, world_time}`는 반환값과 로그로만 쓰인다. 실패 사유: `bad_wound_count`(1 미만), `unknown_player`, `player_dead`, `not_bleeding`(출혈 중인 상처가 없음). 실패하면 아무것도 바뀌지 않는다 |

`ItemConsumption.try_consume`(§14.18)의 일반화:

- 아이템 정의의 사용 효과마다 "지금 적용되는가"를 본다. 먹기·마시기 효과는 조건 없이 적용된다(욕구가 0이어도 소비됨, P2-122 그대로). 지혈 효과는 출혈 중인 상처가 하나라도 있을 때만 적용된다.
- **적용되는 효과가 하나라도 있으면 승인**하고, 적용되지 않는 효과는 건너뛴다. 하나도 없으면 거부하고 아이템을 소비하지 않는다. 그래서 붕대만 있는 아이템은 출혈이 없을 때 `not_bleeding`으로 거부되고 그대로 남는다(먹기와 다른 규칙: 치료품은 낭비되지 않는다, docs/15 P2-141). 음식이면서 지혈도 하는 아이템(지금은 테스트용 정의뿐)은 출혈이 없어도 음식으로 소비된다.
- 검사 순서에 `not_bleeding`이 마지막으로 추가됐다: `not_online` → `consumption_unavailable` → `unknown_player`/`player_dead` → `unknown_item` → `item_not_in_inventory` → `not_consumable` → `bad_need_amount` → `not_bleeding`. 소유 검사가 여전히 정의 검사보다 앞이다.
- 원자성은 §14.18과 같다: 모든 조건을 먼저 검사한 뒤 `remove_player_item`(한 단위) → 적용되는 효과들(`reduce_needs`, `stop_worst_bleeding`) 순서로 확정한다. 거부된 요청은 아이템도 상처도 바꾸지 않는다.
- 대상은 항상 아이템을 쓰는 플레이어 자신이다. 요청에는 대상 플레이어·상처를 지정할 인자가 없다(어느 상처를 멈출지는 서버가 심한 순서로 정한다). P2-T12부터 가까이 있는 다른 플레이어에게도 쓸 수 있다: 이 소비 의도는 그대로 자기 자신만 치료하고, 남을 치료하는 것은 대상 인자가 있는 별도 의도다(§14.27). 상처는 여전히 고를 수 없다.
- 성공 이벤트 `item_consumed`에 `bleeding_stopped_wound_ids: [String]`(심한 순서, 없으면 빈 배열)가 추가됐다. 복제되지 않는다.

#### 복제·정보 공개·저장

- 복제는 기존 경로 그대로다. 줄어든 묶음·없어진 아이템은 `InventoryNet`이 소유자에게만 보낸다(§14.17). 지혈은 §14.14의 본인 전용 이벤트 `player_bleeding_stopped`(`wound_id`)와 본인 스냅샷(`wounds[].is_bleeding`)으로 간다. 결과(`_rpc_consume_result`)는 요청자에게만 간다.
- 정보 공개(ADR-009): 다른 플레이어는 누가 붕대를 썼는지, 누구의 상처가 출혈 중인지·지혈됐는지 어떤 메시지로도 받지 않는다. 다른 플레이어가 상처에 대해 받는 것은 여전히 피격 순간의 공개 `player_wounded`(부위·종류)뿐이다(테스트: 다른 클라이언트의 생존 이벤트·결과·인벤토리 메시지 0개, 공개 피격 이벤트의 키 목록 고정).
- 저장: 먹기와 같다(§14.18). 붕대 사용만으로는 저장하지 않고 다음 저장에 들어가며, `InventoryNetSettings.save_after_consume`을 켜면 결과 전송 전에 저장한다. 지혈 상태는 기존 `Wound.is_bleeding`(생존 fragment)이라 스키마 변경이 없다. 비정상 종료 뒤에는 "붕대도 돌아오고 출혈도 돌아온" 마지막 저장으로 복구된다.

클라이언트 표시(`scripts/presentation/`): 사용 키가 종류별로 나뉘었다. `ConsumeIntentPolicy.Kind`(FOOD/DRINK/BANDAGE)와 `first_item_id_of_kind(inventory, catalog, kind)`가 인벤토리 미러에서 그 종류의 첫 아이템을 고르고(P2-T3의 `first_consumable_item_id`를 대체), `count_of_kind`가 보유 수를 센다. 키는 `ClientPresentationSettings.consume_key`(음식, 기본 F. 이름은 P2-T3 그대로), `drink_key`(물, 기본 G), `bandage_key`(붕대, 기본 B)이고 `ClientInputActions.USE_ACTION_KINDS`가 액션과 종류를 잇는다. 세 키는 서로 달라야 한다(설정 검증). 생존 HUD 끝에 `ClientPresentationFormatter.build_treatment_lines`의 줄 "출혈 중 (N곳) | 붕대 M개 [B]"(출혈이 없으면 "출혈 없음")이 붙는다. 결과 문구는 "아이템 사용 승인/거부: 사유"로 바뀌었다.

테스트: `tests/unit/bandage_test.gd`(심한 순서와 동률 규칙, `stop_worst_bleeding`의 성공·이벤트·거부 사유, 붕대 사용 뒤 출혈 피해가 멈춤, 정의의 상처 수만큼 지혈, 출혈이 없으면 거부되고 묶음이 그대로임, 죽은 플레이어 거부, 음식+붕대 효과 아이템, 정의 데이터와 검증, 기본 개발용 월드의 붕대, 저장 → 재생성 → 로드), `tests/integration/bandage_net_test.gd`(서버 1 + 클라이언트 2, 실제 ENet: 붕대를 쓰면 서버와 본인 미러의 상처 출혈 상태·인벤토리가 일치하고 다른 클라이언트는 아무것도 받지 않음, 출혈이 없을 때의 거부, 조작된 요청 13종(남의 붕대, 상처 ID를 아이템 ID로 보냄, 형식 오류)과 인자를 더 붙인 호출, 죽은 플레이어, 저장 방침과 서버 재시작), `tests/unit/client_presentation_test.gd`(종류별 첫 아이템 선택과 보유 수, 키 등록·검증, 출혈·붕대 HUD 줄).

### 14.22 치료제(P2-T7, 사용자 결정 2026-11-15)

플레이어가 들고 있는 치료제 한 단위를 쓰면 서버가 그 플레이어의 감염을 해제한다. 치료 가능한 단계까지만이다. §14.6의 서버 seam `apply_infection_treatment`을 아이템과 연결한 것이며 치료 규칙 자체(설정된 최대 단계까지 성공, `not_infected`, `too_late`)는 바꾸지 않았다. 임시 가정은 docs/15 §12.2 P2-146~P2-149.

구성: `ItemDefinition.cures_infection`, `SurvivalService.check_infection_treatment`(사전 검사), `ItemConsumption`의 치료 효과(§14.21의 일반 규칙에 효과 하나 추가), 개발용 아이템 정의 `dev_cure`, 개발용 월드 배치, 클라이언트 치료제 키와 HUD 줄. **새 RPC 없음, 메시지 형식 변경 없음**(§14.18의 소비 의도 그대로. 결과 사유 코드 `not_infected`, `too_late`가 소비 결과에도 나올 수 있게 됐다).

#### 데이터

- `ItemDefinition.cures_infection`(bool, 기본 false): 한 단위가 감염을 해제하는 아이템. **어느 단계까지 듣는지는 아이템 데이터가 아니라 서버 규칙**(`SurvivalSettings.infection_treatment_max_stage`, 기본 `EARLY`)이다. 치료제마다 다른 단계·품질은 없다(docs/15 P2-146).
- `is_consumable()`에 포함된다. 개발용 정의 `dev_cure`: 최대 스택 3. 개발용 월드에 2개 묶음 하나를 (−4, 0, 0)에 놓는다.

#### 서버 규칙

- `SurvivalService.check_infection_treatment(player_id) -> String`: `apply_infection_treatment`이 지금 성공하면 `""`, 아니면 그 실패 사유(`unknown_player`, `player_dead`, `not_infected`, `too_late`). 상태를 바꾸지 않는다. `apply_infection_treatment`은 이 검사를 쓰도록 정리했고 동작·이벤트(`player_infection_cured`: `player_id`, `source_id`, `from`, `world_time`)는 그대로다. 아이템이 일으킨 치료의 `source_id`는 그 아이템 인스턴스 ID다.
- `ItemConsumption.try_consume`: 치료 효과는 "감염돼 있고 치료 가능한 단계"일 때만 적용된다. §14.21의 일반 규칙(적용되는 효과가 하나라도 있으면 승인, 없으면 거부·보존) 그대로라서, 치료제만 있는 아이템은 **감염되지 않았으면 `not_infected`, 단계가 지났으면 `too_late`로 거부되고 소비되지 않는다**. 검사 순서의 끝에 `not_infected`/`too_late`가 추가됐다(지혈과 치료 효과가 모두 있고 둘 다 적용되지 않으면 지혈 쪽 사유 `not_bleeding`이 먼저다).
- 원자성은 §14.18·§14.21과 같다: 모든 조건을 먼저 검사한 뒤 `remove_player_item`(한 단위) → 적용되는 효과 순서로 확정한다. 거부된 요청은 아이템도 감염 상태도 바꾸지 않는다(단위 테스트: 거부 경우마다 인벤토리 스냅샷과 생존 fragment가 그대로이고 트랜잭션·이벤트가 0개).
- 해제는 기존 규칙대로 감염 상태를 통째로 초기화한다(단계·경과 시간·노출 경로·감염원 모두). 면역은 없다: 다시 노출되면 다시 감염될 수 있고 단계 시계는 처음부터다. 이미 받은 감염 체력 감소는 돌려주지 않는다.
- 대상은 항상 아이템을 쓰는 플레이어 자신이다(요청에 대상 인자가 없다). P2-T12부터 다른 플레이어에게도 쓸 수 있다(대상 인자가 있는 별도 의도, §14.27). 그 경우 결과 사유(`not_infected`, `too_late`, 승인)로 상대의 감염 여부가 치료하는 쪽에 드러난다: 사용자가 감수하기로 한 범위이고 그 밖의 정보는 드러나지 않는다.
- 성공 이벤트 `item_consumed`에 `infection_cured_from: String`(해제된 단계 이름, 치료가 없었으면 `""`)이 추가됐다. 복제되지 않는다.

#### 복제·정보 공개·저장

- 복제는 기존 경로 그대로다. 인벤토리 변화는 `InventoryNet`이 소유자에게만(§14.17), 치료는 §14.14의 본인 전용 이벤트 `player_infection_cured`와 본인 스냅샷(`infection_stage: "none"`)으로 간다. 결과는 요청자에게만 간다.
- 정보 공개(ADR-009): 감염 여부와 단계는 본인만 안다. 다른 플레이어는 감염도, 치료제 사용도, 거부 사유도 받지 않는다(테스트: 감염 → 치료 → 거부가 일어나는 동안 다른 클라이언트의 생존 이벤트 0개·생존 미러 변경 알림 0회·결과 0개·인벤토리 메시지 0개, 이벤트 기록에 감염 관련 단어 없음).
- 거부 사유와 정보: 요청자가 거부 사유로 알게 되는 것은 **자기 자신의** 감염 상태뿐이고, 그것은 이미 본인 HUD에 나오는 정보다(잠복기에도 본인은 감염 단계를 받는다, §14.14). 그래서 지금 설계에서는 "감염되지 않았으면 소비 없이 거부"가 새 정보를 주지 않는다. 다만 이후 "잠복기에는 본인도 감염 여부를 모른다"로 바뀐다면, 이 규칙은 치료제를 눌러 보는 것만으로 감염 여부를 알아내는 수단이 된다(거부 = 비감염). 그때는 "감염과 무관하게 소비된다"로 바꿔야 한다. 제품 결정이라 docs/15 P2-147에 [사용자 확인 필요]로 적었다.
- 저장: 먹기·붕대와 같다(§14.18). 사용만으로는 저장하지 않고 다음 저장에 들어간다. 감염 상태는 기존 생존 fragment라 스키마 변경이 없다.

클라이언트 표시: `ConsumeIntentPolicy.Kind.CURE`, 키 `ClientPresentationSettings.cure_key`(기본 V), 액션 `ClientInputActions.USE_CURE`. 사용 키 넷(음식·물·붕대·치료제)은 서로 달라야 한다. 생존 HUD의 치료 줄이 둘이 됐다: "출혈 … | 붕대 M개 [B]"와 "감염: 단계 | 치료제 M개 [V]"(감염이 없으면 "감염 없음"). HUD는 "지금 치료가 듣는 단계인가"를 판단하지 않는다(서버 규칙이고 거부 사유 `too_late`로 알린다).

테스트: `tests/unit/cure_test.gd`(사전 검사와 치료 규칙의 일치, 잠복·초기 단계에서 해제와 이벤트·한 트랜잭션·이후 진행 없음, 진행·중증·말기에서 거부되고 묶음과 감염이 그대로임, 비감염·남의 것·월드의 것·오프라인·죽은 플레이어 거부, 치료 가능 단계가 설정에서 옴, 재감염과 재치료, 지혈+치료 효과 아이템의 네 경우, 정의 데이터, 기본 개발용 월드의 치료제, 저장 → 재생성 → 로드), `tests/integration/cure_net_test.gd`(서버 1 + 클라이언트 2, 실제 ENet: 감염 → 치료제 → 서버와 본인 미러의 감염 단계가 none이고 다른 클라이언트는 아무것도 받지 않음, 비감염 거부, 남을 치료할 수 없음(남의 치료제, 플레이어 ID를 아이템 ID로 보냄, 인자를 더 붙인 호출), 너무 늦은 단계의 거부와 초기 단계의 승인, 저장 방침과 서버 재시작), `tests/unit/client_presentation_test.gd`(치료제 선택·키·검증, 감염·치료제 HUD 줄).

### 14.23 수면(P2-T8, 사용자 결정 2026-11-15)

플레이어가 "눕기"와 "일어나기" 의도를 보내면 서버가 쉬는 동안 그 플레이어의 피로를 낮춘다. 이 절이 §14.6의 "피로는 시간에 따라 증가한다"보다 우선한다(쉬는 플레이어의 피로는 줄어든다). 임시 가정은 docs/15 §12.3 P2-150~P2-158.

**P2-T10에서 바뀐 것(§14.25가 우선)**: 회복 속도(월드 8시간 → 3.2시간), 위험할 때 저절로 깸(시간 피해로 누운 채 죽지 않음), 위험할 때 눕기 거부, 자는 중 피격은 죽이지 않음. 아래 본문에서 해당하는 곳에 표시했다.

**P2-T11에서 바뀐 것(§14.26)**: 자는 것은 자세 모델(서 있음/엎드림/누워 잠)의 한 상태가 됐다. 눕기·일어나기는 이 절의 휴식 RPC로도, `PostureNet`의 "원하는 자세" 의도(`resting`/`standing`)로도 요청할 수 있고 둘 다 `SurvivalService.start_rest`/`stop_rest`로 끝나 규칙이 같다(이 절의 RPC·형식·테스트는 그대로다). 엎드린 채 누우면 엎드림이 끝나고, 깨면 서 있는 자세다. 자는 플레이어는 좀비에게 조금 덜 보인다(가시성 0.8).

구성: `SurvivalSettings`(휴식 수치 2개), `SurvivalService`(휴식 상태와 규칙), `ServerSystem.player_action_block_reason`의 뜻 확장, `CombatService`·`ItemConsumption`(휴식 중 거부), `SurvivalNetModule`(휴식 의도 RPC와 결과, 복제), `SurvivalNetSettings`(요청 빈도), `ClientSurvivalState`(누가 누워 있는지), 클라이언트 휴식 키·HUD·누운 캡슐. `network_service.gd`는 수정하지 않았다.

**프로토콜 변경 있음**: RPC 2개(`_rpc_request_rest`, `_rpc_rest_result`)가 새로 생기고, 생존 본인 스냅샷·공개 행·접속 조각에 `resting`이 추가됐으며(스키마 3, §14.14), 공개·본인 이벤트 `player_rest_started`/`player_rest_ended`가 생겼다. `BuildInfo.PROTOCOL_VERSION`을 6으로 올렸다(P2-T6~T8 묶음에서 한 번).

#### 데이터

`SurvivalSettings`(`data/tuning/survival_settings.tres`):

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `rest_fatigue_hours_from_max` | 3.2(P2-T10 전에는 8.0) | 쉬어서 피로가 최대(100)에서 0이 되는 데 걸리는 **월드 시간(달력 시간)**. 24배속에서 실제 8분(전에는 20분). 쉬는 동안의 피로 변화율은 `−need_max / (이 값 × 3600)` 월드초당이고, 쉬는 동안 피로는 오르지 않는다 |
| `rest_hunger_thirst_rate_multiplier` | 1.0 | 쉬는 동안 허기·갈증 증가율에 곱하는 값. 1 = 깨어 있을 때와 같다(계속 오른다). 0이면 쉬는 동안 오르지 않는다 |

둘 다 유한값이어야 하고 첫째는 0보다 커야 하며 둘째는 0 이상이어야 한다(`validate()`).

#### 서버 규칙(`SurvivalService`, §14.6에 추가)

| API | 계약 |
|---|---|
| `is_resting(player_id) -> bool` | 누워 쉬는 중인지. 모르는 플레이어는 false |
| `start_rest(player_id) -> ActionResult` | 눕는다. 성공 이벤트 `{event_type: "player_rest_started", player_id, world_time}`를 돌려주고 큐·로그에 남긴다. 실패 사유(순서대로): `unknown_player`, `player_dead`, `not_online`, `already_resting`, `cannot_rest_<위험>`(P2-T10, §14.25). 실패하면 아무것도 바뀌지 않는다. 피로가 0이어도, 출혈·감염 중이어도 누울 수 있다. 단 P2-T10부터 깨는 조건에 이미 해당하면(체력 30% 이하, 허기·갈증 위험, 감염 말기) 누울 수 없다 |
| `stop_rest(player_id) -> ActionResult` | 일어난다. 성공 이벤트 `{event_type: "player_rest_ended", player_id, cause: "requested", world_time}`. 실패 사유: `unknown_player`, `not_resting` |

쉬는 동안:

- **피로**: 설정 속도로 줄고 0 아래로 내려가지 않는다. 0이 돼도 일어나지 않는다(일어나기 의도, 피격, 사망, 퇴장으로만 끝난다). 범주가 바뀌면 기존 `need_category_changed` 이벤트가 나간다.
- **허기·갈증**: 계속 오른다(설정 배율). P2-T8에서는 쉬는 중에도 굶주림·탈수로 죽을 수 있었으나, P2-T10부터 허기나 갈증이 위험 범주에 닿는 순간 깬다(§14.25).
- **이동 불가**: `player_movement_multiplier`가 0을 돌려준다. `ServerWorld.step_movement`가 그 플레이어를 건너뛰므로 이동 의도는 받아들여지지만(요청 자체를 거부하지는 않는다) 위치가 바뀌지 않는다. 이동 의도로는 깨지 않는다. 의도에 실린 yaw는 반영된다(누운 채 방향만 바뀐다). 발소리는 이동 거리로만 생기므로(§14.11) 나지 않는다.
- **공격·아이템 행동 불가**: `player_action_block_reason`이 `player_resting`을 돌려준다(죽은 플레이어의 `player_dead`가 먼저다). 이 훅을 묻는 곳이 모두 거부한다: 줍기·내려놓기(`ServerWorld.try_pickup`/`try_drop_item`, §14.19와 같은 경로), 근접 공격(`CombatService.request_melee_attack`: `player_dead` 다음에 추가, 스태미나·쿨다운·소음·이벤트 없음, §14.10), 아이템 사용(`ItemConsumption.try_consume`: `player_dead` 다음에 추가). 누운 채로는 먹거나 붕대를 감을 수 없고 먼저 일어나야 한다. 거부된 요청은 플레이어를 깨우지 않는다. 훅의 뜻이 "아이템을 다룰 수 있는가"에서 "행동할 수 있는가"로 넓어졌다(docs/15 P2-129에서 예고한 통합).
- **피해**: 출혈·굶주림·탈수·감염의 시간 피해는 계속 적용된다. 피해 자체는 깨우지 않지만, P2-T10부터 그 피해로 체력이 기준(최대의 30%) 이하가 되는 순간 깬다(§14.25: 누운 채 죽지 않는다). 자연 회복도 조건(모든 욕구 양호, 출혈·감염 체력 감소 없음)이 맞으면 쉬는 중에 그대로 일어난다. 피로가 주의 이상이던 플레이어는 쉬어서 피로가 양호가 되는 순간부터 회복이 시작된다.

휴식이 끝나는 경우:

| 원인 | 이벤트 `player_rest_ended`의 `cause` | 설명 |
|---|---|---|
| 일어나기 의도 | `requested` | `stop_rest` |
| 피격 | `damaged` | `apply_damage`가 성공하면 그 자리에서 깬다(좀비 공격 포함). P2-T10부터 자는 중의 피격은 죽이지 않으므로(§14.25) 항상 깬다. 이벤트 순서는 `player_wounded` → `player_rest_ended` |
| 위험(P2-T10) | `low_health`, `thirst`, `hunger`, `infection` | 체력이 기준 이하, 갈증·허기가 위험 범주, 감염이 설정 단계에 도달한 순간(§14.25) |
| 사망 | `died` | 순서는 (시간 피해 묶음) → `player_rest_ended` → `player_died`. 새 캐릭터는 서서 시작한다. P2-T10부터 누운 채 죽는 경우는 감염 기상 단계를 끈 설정에서의 좀비화뿐이다 |
| 퇴장 | 이벤트 없음 | `on_player_offline`에서 조용히 해제한다. 다른 클라이언트는 그 플레이어 자체를 지운다. 다시 접속하면 서 있다 |

구간 적분(§14.6, §14.16): 쉬는 플레이어의 욕구 변화율만 다르다. `_advance_player`가 구간마다 그 플레이어가 쉬는 중인지 읽어 욕구 변화율(`SurvivalSettings.resting_need_rate_per_world_sec`: 피로는 음수)을 고른다. 음수 변화율에 맞춰 세 곳을 일반화했다: (1) 자연 회복 구간은 "모든 욕구가 양호한 시간"인데, 내려가는 욕구가 주의 임계를 지나는 시각부터 열리고 올라가는 욕구가 임계에 닿는 시각에 닫힌다. (2) 스태미나 회복의 욕구 배율 경계는 양방향 임계 통과를 모두 센다. (3) 욕구 값은 0~최대로 자른다. 그래서 큰 틱 하나와 60Hz 틱 여러 개의 결과가 같다(배율 24에서 피로·허기·갈증·체력·스태미나를 비교하는 테스트, 허용 오차 0.01). 한 틱 안에서 휴식이 끝나는 경우는 사망과, P2-T10부터의 위험 기상이다(§14.25: 기상 시점이 구간 경계이고 그 뒤는 깨어 있는 변화율을 쓴다). 틱 도중에 시작되지는 않는다(시작은 틱 사이의 요청이다).

좀비: 규칙을 바꾸지 않았다. 쉬는 플레이어도 살아 있고 접속 중인 플레이어라서 지금까지와 똑같이 시야에 들면 추격·공격 대상이다. 덜 보이지도 더 잘 보이지도 않고, 소리를 내지 않는다는 것만 다르다(발소리가 없으므로 소리로는 찾아오지 않는다). 첫 공격이 플레이어를 깨운다(docs/15 P2-156). P2-T10부터 그 첫 공격은 체력을 1 아래로 내리지 못한다(§14.25). 자는 플레이어가 덜 보이게 되는 것은 P2-T11(§14.26)이다.

저장: 쉬는 상태는 **저장하지 않는다**. 생존 fragment(스키마 v4)와 world_state는 그대로다. 근거: 퇴장하면 해제되므로 정상 종료(서버가 플레이어를 내보낸 뒤 저장)로는 "쉬는 중"이 저장될 일이 없고, 자동 저장 직후 비정상 종료한 경우에도 재시작 뒤에는 접속자가 없어 쉬는 사람이 있을 수 없다. 낮아진 피로는 기존 필드 `fatigue`로 저장된다. 눕기·일어나기는 그것만으로 저장을 일으키지 않는다.

#### 네트워크 메시지(`SurvivalNetModule`에 추가)

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_rest(request_id: int, lie_down: bool)` | 0 reliable | 아래 "요청 검증" |
| S→요청자 | `_rpc_rest_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |

의도 설계: 토글이 아니라 **원하는 상태**를 보낸다(`lie_down`: true = 눕기, false = 일어나기). 이유: 클라이언트 미러가 한 박자 늦을 때(예: 방금 피격으로 깼는데 일어나기 키를 누름) 토글은 반대 동작(다시 눕기)이 되지만, 원하는 상태를 보내면 `not_resting`으로 거부될 뿐이다. 대상 플레이어 인자는 없다: 행위자는 보낸 peer의 플레이어이고, 다른 플레이어를 눕히거나 깨울 수 없다. 인자를 더 붙인 호출은 엔진이 거부한다(테스트로 고정).

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 바뀌지 않고 `rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`가 int가 아니거나 `lie_down`이 bool이 아님(정수 1, 문자열, null, 배열 모두 거부) | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `rate_limited` | peer별 토큰 버킷(`SurvivalNetSettings.rest_intent_rate_per_sec`/`rest_intent_burst`, 기본 4/s·버스트 4). 형식이 틀린 요청은 토큰을 쓰지 않는다 | 보냄 |
| 5 | `rest_unavailable` | 월드에 생존 시스템이 없음(조립 오류) | 보냄 |
| 6 | `SurvivalService`의 사유(`player_dead`, `already_resting`, `not_resting` 등) | 규칙이 거부. 정상 플레이에서 흔하므로 횟수만 센다 | 보냄 |

승인되면 서버는 그 자리에서 대기 중인 생존 이벤트를 내보낸 뒤 결과 `(request_id, true, "")`를 보낸다. 같은 채널이라 요청자는 자기 상태 변화(본인 이벤트)를 결과보다 먼저 받는다.

복제와 정보 공개(ADR-009):

| 받는 쪽 | 받는 것 |
|---|---|
| 본인 | 본인 스냅샷의 `resting`, 이벤트 `player_rest_started`(`world_time`), `player_rest_ended`(`cause`, `world_time`), 그리고 기존대로 자기 피로 범주(`need_category_changed`, 본인 스냅샷) |
| 다른 플레이어 | 공개 이벤트 `player_rest_started`/`player_rest_ended`(`scope`, `event_type`, `player_id`, `world_time`뿐), 접속 조각과 새 접속자 알림의 공개 행 `{player_id, alive, resting}` |

"누워 있음"은 옆에서 보면 보이는 사실이라 공개한다(피격 부위, 사망과 같은 부류). 다른 플레이어가 받지 않는 것: 피로를 비롯한 욕구의 수치와 범주, 일어난 원인(`cause`), 쉬어서 무엇이 회복됐는지. 원인 중 `damaged`와 `died`는 같은 순간의 공개 `player_wounded`/`player_died`로 짐작할 수 있다. 거리·시야 제한은 없다(다른 공개 이벤트와 같다, P2-115). 늦게 접속한 플레이어는 접속 조각으로 누가 누워 있는지 받는다.

`ClientSurvivalState`: `is_resting(player_id) -> bool`(본인과 다른 플레이어 모두), 시그널 `player_resting_changed(player_id, resting)`. 본인 스냅샷과 공개 행에 `resting`이 없거나 bool이 아니면, 또는 죽었는데 `resting`이 true이면 그 페이로드를 통째로 버린다. 사망·새 캐릭터 이벤트는 그 플레이어의 `resting`을 false로 둔다.

클라이언트 표면(`SurvivalNetModule`): `request_rest(lie_down: bool) -> int`(요청 번호, 1부터. join 전이면 `NO_REQUEST`), `signal rest_result(request_id, ok, reason)`, `send_raw_rest_request(request_id, lie_down)`(테스트 전용).

클라이언트 표시(`scripts/presentation/`): 휴식 키(`ClientPresentationSettings.rest_key`, 기본 R)를 누르면 본인 미러가 누워 있으면 "일어나기", 아니면 "눕기"를 보낸다(요청 사이 최소 간격 `rest_min_interval_sec`). 휴식 키는 사용 키 넷과 달라야 한다. 생존 HUD 끝에 "눕기 [R]" 또는 "휴식 중 (피로 회복) | 일어나기 [R]" 줄이 붙는다(죽은 캐릭터에게는 없다). 누워 있는 플레이어의 캡슐은 본인 것이든 남의 것이든 `rest_tilt_rad`만큼 기울여 바닥에 눕히고 색은 살아 있는 색 그대로다(죽은 캡슐은 어두운 색). 결과는 사용 결과와 같은 자리에 "휴식 요청 승인/거부: 사유"로 표시한다.

테스트: `tests/unit/rest_test.gd`(설정 기본값·검증, 눕기·일어나기의 이벤트와 거부 사유, 피로 감소 속도와 깨어 있는 플레이어와의 비교, 0 하한과 범주 이벤트, 허기·갈증 배율 설정, 틱 크기 무관(1틱·1500틱·7틱), 달력 시간 배율(1배와 24배), 이동 불가, 공격·줍기·내려놓기·아이템 사용 거부, 피격 시 깸과 이벤트 순서, 사망·퇴장 해제와 새 캐릭터, 시간 피해로는 깨지 않고 죽을 수 있음, 저장에 들어가지 않음과 재시작), `tests/integration/rest_net_test.gd`(서버 1 + 클라이언트 2~3, 실제 ENet: 눕기 → 서버·본인 미러·다른 클라이언트 미러 일치, 이동 의도 무시, 피로 범주가 본인 미러에만 반영, 다른 클라이언트가 받는 이벤트의 키 목록 고정, 일어나기 뒤 이동 재개, 좀비 공격으로 깸과 양쪽 이벤트, 휴식 중 공격·줍기 거부, 휴식 중 사망, 조작된 요청 8종과 잘못된 상태·남을 깨우려는 요청·인자를 더 붙인 호출·클라이언트가 보낸 서버 메시지, join 전 요청, 빈도 초과, 늦은 접속과 누운 채 퇴장·재접속, 저장되지 않음과 서버 재시작, 설정·검증 규칙과 RPC 구성, 미러의 페이로드 검증), `tests/unit/client_presentation_test.gd`(휴식 키 등록·검증, HUD 줄, 결과 문구, 캡슐 자세).
### 14.24 캐릭터 이름·외형 커스터마이징(P2-T9, docs/00 ADR-015)

플레이어는 캐릭터를 만들 때 이름과 외형을 정한다. 서버가 검증하고 저장하며, 월드에 있는 모든 캐릭터의 이름과 외형을 모든 접속자에게 복제한다. 캐릭터가 아직 없는 접속자는 월드에 존재하지 않는다. 영구 사망(§14.19) 뒤의 새 캐릭터는 대기 시간이 지난 뒤 **플레이어가 만들어야** 시작한다. 전용 서버에서는 이 절이 §14.19의 "대기 시간 뒤 새 캐릭터가 저절로 시작한다"보다 우선한다. 임시 가정은 docs/15 §13 P2-160~P2-179.

구성: 외형 정의 `AppearanceOption`·`AppearanceSlot`(정적 Resource)과 `AppearanceCatalog`, `CharacterSettings`(이름 규칙 등), `CharacterNameRules`, `CharacterProfile`(런타임 상태), `CharacterRules`(모두 `scripts/domain/player/`), `PlayerState.character`(플레이어 파일 스키마 v5), `ServerWorld`(접속과 월드 진입의 분리, `create_character`), `ServerSystem` 훅 2개, `SurvivalService`(생성 필수일 때 자동 시작하지 않음), NetModule `CharacterNetModule`과 미러 `ClientCharacterState`, `SurvivalNetModule`·`ClientSurvivalState`(캐릭터 없는 접속자의 접속 조각), 클라이언트 생성 화면·캡슐 외형·이름표, 실행 인자 `--character-name=`.

**프로토콜 변경 있음**: 새 모듈 `CharacterNet`(RPC 4개와 접속 조각), 캐릭터가 없는 접속자라는 새 상태(누구의 스냅샷에도 없고, `_rpc_player_joined`는 첫 캐릭터가 생길 때 나간다), `SurvivalNet` 접속 조각의 `self` 생략 형식. P2-T9에서 `BuildInfo.PROTOCOL_VERSION`을 7로 올렸다. 게임 연결 1단계는 CharacterNet·NpcNet의 외형 칸과 머리 ID가 달라져 28에서 29로 올렸다. C안 3C는 생성 요청의 세부 외형 인자와 행의 `look` 키 때문에 30으로 올린다. 서버와 클라이언트 모두 30이어야 한다.

**`network_service.gd`를 수정했다**(P2-0 동결 이후 처음, 아래 "접속과 월드 진입" 참조). 접속 핸드셰이크의 인자와 응답 형식은 그대로이고, "캐릭터 없는 접속자를 다른 peer에게 알리지 않는다"는 조건과 공개 헬퍼 `announce_player_entered(player_id)` 하나가 추가됐다.

#### 실제 서버에 적용되는 기본 동작

| 실행 방식 | 캐릭터 생성 | 어디서 정해지나 |
|---|---|---|
| 전용 서버(`tools/run_server.sh`, `--server`, 서버 빌드) | **필수**. 처음 접속한 플레이어는 캐릭터를 만들기 전까지 월드 밖이고, 죽은 뒤에는 대기 시간이 지나고 플레이어가 새 캐릭터를 만들어야 시작한다 | `data/tuning/character_settings.tres`의 `server_requires_character_creation`(기본 true). `GameBootstrap`이 서버를 시작할 때 이 값을 `CompositionConfig.require_character_creation`에 넣는다 |
| 조립을 직접 만드는 코드(`CompositionConfig.from_defaults()`를 쓰는 테스트·도구, `ServerWorld.new()`) | **불필요(호환 기본값)**. `ServerWorld.join()`이 캐릭터 없는 플레이어에게 기본 캐릭터(기본 이름 + 항목별 기본 선택지)를 바로 주고, 죽은 뒤에는 P2-T4처럼 대기 시간 뒤 저절로 다음 캐릭터가 시작한다(이름·외형은 그대로) | `CompositionConfig.require_character_creation`의 기본값 false, `ServerWorld.require_character_creation`의 기본값 false |

호환 기본값을 둔 이유: P2-T9 이전의 단위·통합 테스트 수백 개가 "`world.join()` 직후 플레이어가 월드에 있다"를 전제로 한다. 생성 필수 동작은 새 테스트(`character_creation_test`, `character_net_test`, `character_creation_screen_test`)와 프로세스 3개 스모크가 확인한다. Phase 1·2 수용 시나리오는 호환 기본값으로 실행된다.

화면 없이 만드는 경로(헤드리스·자동 클라이언트): 클라이언트 실행 인자 `--character-name=<이름>`. 서버가 "만들 수 있다"고 알릴 때마다(접속 직후, 죽은 뒤 대기 시간이 지났을 때) 그 이름과 기본 외형으로 생성 의도를 자동으로 보낸다. 서버가 거부하면(예: 이름 규칙 위반) 오류 로그를 남기고 자동 경로를 끈다(요청 반복 없음). 이 인자가 없으면 생성 화면이 뜬다. `tools/smoke_test.sh`의 두 클라이언트가 이 인자를 쓴다. 코드에서는 `CharacterNetModule.set_auto_create(name, appearance = {})`.

#### 데이터: 외형 정의

`resources/definitions/appearance/*.tres`에 항목(`AppearanceSlot`) 하나당 파일 하나. 선택지(`AppearanceOption`)는 그 파일의 하위 Resource다. `AppearanceCatalog.load_directory()`가 폴더의 모든 파일을 읽고 `sort_order`(같으면 ID) 순으로 정렬한다. **항목이나 선택지를 늘리려면 파일만 고치면 된다**: 서버 검증, 저장, 복제, 생성 화면이 모두 카탈로그에서 읽는다(생성 화면에 새 항목 행이 생기는 것을 테스트로 고정).

| `AppearanceSlot` 필드 | 뜻 |
|---|---|
| `slot_id` | 안정된 snake_case ID(저장·전송에 쓰인다. 이름을 바꾸지 않는다) |
| `display_name` | 생성 화면에 표시하는 문구 |
| `sort_order` | 생성 화면에서의 순서 |
| `kind` | `style`(이름만 있는 모양), `color`(선택지의 `color`), `scale`(선택지의 `scale`) |
| `visual_role` | 임시 캡슐에 나타나는 방식: `""`(아직 표시 불가), `capsule_color`(`color` 항목만), `capsule_height`·`capsule_radius`(`scale` 항목만). 역할 하나에 항목 하나 |
| `options` | `AppearanceOption` 목록: `option_id`(안정된 ID), `display_name`, `color`, `scale` |
| `default_option_id` | 고르지 않았을 때의 선택지(이전 저장, 화면 없는 클라이언트, 나중에 추가된 항목) |

검증(`AppearanceSlot.validate`, `AppearanceCatalog.add`): ID 형식과 길이(64자 이하), 중복 선택지 ID, 기본값이 선택지에 있는지, 종류·역할 값, 역할과 종류의 짝, `scale` 범위(0.25~4), 표시 문구 유무, 중복 항목 ID, 같은 역할의 항목 둘, 항목 수 상한 64.

기본 데이터는 13칸이다(docs/15 §40, P2-163 갱신). NPC 전송 상한은 16칸이며 칸·선택지 ID는 각각 16자 이하다.

| 항목 ID | 표시 | 종류 | 선택지 수 | 기본값 | 캡슐 표시 |
|---|---|---|---|---|---|
| `sex` | 성별 | style | 2 | `male` | 표시 불가 |
| `age` | 나이 | style | 3 | `young` | 표시 불가 |
| `body_type` | 체형 | scale | 6(0.85~1.25) | `average` | 반지름 |
| `height` | 키 | scale | 7(0.95~1.05) | `average` | 높이 |
| `skin_tone` | 피부색 | color | 8 | `tone_3` | 표시 불가 |
| `face_shape` | 얼굴형 | style | 4 | `base` | 표시 불가 |
| `hair_style` | 머리 모양 | style | 6 | `short` | 표시 불가 |
| `hair_color` | 머리색 | color | 9 | `black` | 표시 불가 |
| `brow_style` | 눈썹 모양 | style | 5 | `base` | 표시 불가 |
| `beard` | 수염 | style | 5 | `none` | 표시 불가 |
| `glasses` | 안경 | style | 2 | `none` | 표시 불가 |
| `top_color` | 상의 색 | color | 12 | `blue` | 캡슐 색 |
| `bottom_color` | 하의 색 | color | 10 | `denim` | 표시 불가 |

색은 **선택지 팔레트**다. 클라이언트는 색 값이 아니라 선택지 ID만 보내고, 서버는 그 ID가 정의에 있는지만 확인한다. 임의 RGB는 받지 않는다(docs/15 P2-161).

선택(`{항목 ID: 선택지 ID}`, 둘 다 문자열)을 다루는 세 규칙:

| 함수 | 쓰는 곳 | 규칙 |
|---|---|---|
| `check_selection(raw)` | 클라이언트가 보낸 요청 | Dictionary가 아니거나 키·값이 문자열이 아니면 `bad_type`, 항목 수보다 많으면 `appearance_too_large`(순회 전에 판정), 없는 항목 `unknown_appearance_slot`, 없는 선택지 `unknown_appearance_option`. **빠진 항목은 그 항목의 기본값으로 채운다**(거부하지 않는다, docs/15 P2-162) |
| `restore_selection(saved)` | 저장을 읽을 때 | 실패하지 않는다. 없어진 항목은 버리고, 없어진 선택지와 새로 생긴 항목은 기본값. 데이터를 고쳤다고 저장이 안 읽히는 일이 없게 한다 |
| `is_complete_selection(selection)` | 클라이언트 미러 | 모든 항목이 있고 그 밖의 키가 없으며 선택지와 성별·수염 조합이 모두 유효 |

`CharacterRules.check_request`는 항목별 기본값 적용과 ID 검사 뒤, 특성 검사 전에 `sex=female`이고 `beard`가 `none`이 아닌 요청을 `beard_not_allowed`로 거부한다. `NpcDefinition.validate_against`도 같은 조합을 거부한다. 무작위 선택에서는 여성의 수염을 `none`으로 맞춘다. 생성 화면에서도 수염 줄을 숨기고 요청에는 `beard=none`을 포함한다.

#### 데이터: 이름 규칙

`CharacterSettings`(`data/tuning/character_settings.tres`). 모든 값이 PROVISIONAL이다.

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `server_requires_character_creation` | true | 전용 서버가 캐릭터 생성을 요구하는지(위 표) |
| `name_min_length` / `name_max_length` | 2 / 16 | 정리한 뒤의 글자 수(유니코드 코드 포인트. 한글 한 글자 = 1). 상한은 프로토콜 한계 64 이하 |
| `allowed_codepoint_ranges` | 공백, 0-9, A-Z, a-z, 한글 음절(가-힣) | 허용 문자를 `[처음, 끝]` 코드 포인트 쌍으로 적는다. 쌍을 추가하면 다른 문자도 허용된다. 제어 문자가 든 범위는 설정 검증에서 거부한다 |
| `banned_words` | 빈 목록 | 금칙어(대소문자 무시, 글자 사이 공백 무시). 지금은 seam만 있다 |
| `allow_duplicate_names` | true | false면 다른 플레이어의 현재 캐릭터와 같은 이름(대소문자 무시)을 `name_taken`으로 거부한다. 접속하지 않은 플레이어의 캐릭터도 포함한다 |
| `default_name` | `생존자` | 이름을 정한 적 없는 캐릭터의 이름(P2-T9 이전 저장, 호환 기본값의 기본 캐릭터). 이름 규칙을 통과해야 한다 |
| `share_character_generation` | false | 다른 플레이어에게 세대 번호를 알릴지(아래 "복제와 정보 공개") |
| `create_intent_rate_per_sec` / `create_intent_burst` | 1 / 3 | 생성 의도 빈도 제한(peer별 토큰 버킷) |
| `save_after_create` | true | 캐릭터가 만들어지면 결과를 보내기 전에 월드를 저장 |
| `max_player_id_length` | 128 | 클라이언트 미러의 방어용 길이 한계 |

`CharacterNameRules`(순수 함수. 생성 화면과 서버가 같은 코드를 쓰고 서버의 판정이 최종이다):

1. 원문이 64자를 넘으면 처리하기 전에 `name_too_long`.
2. 정리: 앞뒤의 공백·탭·줄바꿈·제어 문자를 잘라내고, 이름 안의 연속된 공백을 하나로 줄인다. **그 밖의 문자는 지우거나 바꾸지 않는다.**
3. 검사(순서대로): 빈 이름 `name_empty`, 짧음 `name_too_short`, 김 `name_too_long`, 허용 범위 밖 문자(이름 안의 제어 문자·탭·줄바꿈, 문장 부호, 한글 자모, 한자·가나, 전각 공백, 이모지 등) `name_bad_characters`, 금칙어 `name_banned`.

서버가 저장하고 복제하는 이름은 정리된 이름이다. 유니코드 정규화는 하지 않는다(분해된 자모로 들어온 한글은 허용 범위 밖이라 거부된다, docs/15 P2-177).

#### 상태 모델

`PlayerState.character: CharacterProfile`(이름 + 외형 선택). null이면 아직 캐릭터를 만든 적이 없다. `character_generation`(§14.19)은 그대로 1부터이고, 캐릭터가 없을 수 있는 것은 세대 1뿐이다(저장 검증).

`ServerWorld`는 **접속**과 **월드 진입**을 나눈다.

| 상태 | `is_player_connected` | `is_online` | 뜻 |
|---|---|---|---|
| 접속하지 않음 | false | false | |
| 접속했고 캐릭터 없음 | true | false | 월드 밖. 생성 필수일 때만 있는 상태 |
| 접속했고 캐릭터 있음(살았거나 죽음) | true | true | 월드 안 |

기존 규칙은 전부 `is_online()`·`online_player_ids()`·`on_player_online()`으로 플레이어를 본다. 그래서 캐릭터가 없는 접속자는 다른 코드 수정 없이: 이동 의도가 `not_online`으로 거부되고, 줍기·내려놓기·아이템 사용·근접 공격이 `not_online`으로 거부되며, 생존 상태(욕구·체력)가 없어 욕구가 오르지 않고 눕기도 거부되고(`unknown_player`), 좀비의 시야·공격 대상이 아니며, 발소리를 내지 않고, 위치 스냅샷과 접속 스냅샷에 없다. 좀비·소음·전투 코드는 수정하지 않았다. 월드 시계는 "월드 안에 누가 있는가"로 일시정지를 판단하므로, 캐릭터 없는 접속자만 있으면 멈춘다.

흐름:

| 순간 | 서버 동작 |
|---|---|
| 처음 접속(생성 필수) | `join()`이 플레이어를 만들고 접속 상태로만 둔다. `character_creation_block_reason` = `""`(만들 수 있음) |
| 첫 캐릭터 생성 | `create_character()` 성공 → 이름·외형 저장, 세대 1, 스폰 지점, 월드 진입(`on_player_online`: 생존 상태가 새로 만들어진다). `player_respawned` 이벤트는 없다 |
| 살아 있는 동안 | 생성 요청은 `character_alive`로 거부. 이름·외형 변경 기능은 없다(docs/15 P2-166) |
| 사망 | §14.19 그대로(소지품이 죽은 자리에 놓이고 죽은 캐릭터는 월드에 남는다). 이름·외형은 죽은 캐릭터의 것으로 남는다 |
| 대기 시간 동안 | 생성 요청은 `respawn_wait`로 거부 |
| 대기 시간 뒤(생성 필수) | **아무 일도 일어나지 않는다.** 플레이어가 만들 때까지 죽은 상태다(시간 제한 없음). 요청이 오면 `start_new_character(player_id, profile)`: 스폰 지점, 빈 인벤토리, 세대 +1, 새 이름·외형, 생존 상태 초기화, `player_respawned` 이벤트 |
| 대기 시간 뒤(호환 기본값) | P2-T4처럼 그 틱에 저절로 시작. 이름·외형은 이전 캐릭터의 것을 이어 쓴다 |
| 캐릭터 없이 퇴장 → 재접속 | 다시 "접속했고 캐릭터 없음" |
| 캐릭터를 가진 채 퇴장 → 재접속 | 접속 즉시 월드 안(생성 불필요). 죽은 캐릭터면 죽은 채로 들어오고, 대기 시간이 지났으면 바로 만들 수 있다 |

#### 서버 API

| API | 계약 |
|---|---|
| `ServerWorld.create_character(player_id, raw_name, raw_appearance, raw_traits = []) -> ActionResult` | 인자는 신뢰하지 않는 값(Variant). 검사 순서: 플레이어 상태(`character_creation_block_reason`) → 요청(`CharacterRules.check_request`: 타입, 이름, 외형, 특성) → 이름 중복. 성공 이벤트 `{event_type: "character_created", player_id, character_generation, name, appearance, position: [x, y, z], first_character: bool, dropped_item_instance_ids}`. 거부되면 아무것도 바뀌지 않는다 |
| `ServerWorld.character_creation_block_reason(player_id) -> String` | `""`이면 지금 만들 수 있다. 사유: `unknown_player`, `not_connected`, 캐릭터가 있는 플레이어에 대해 시스템이 답한 사유(`character_alive`, `respawn_wait`) |
| `ServerWorld.is_player_connected`, `has_character`, `connected_player_ids` | 조회 |
| `ServerWorld.start_new_character(player_id, profile = null)` | §14.19의 것에 `profile` 인자가 생겼다(없으면 이전 이름·외형 유지). 끝에 모든 시스템의 `on_character_started`를 부른다 |
| `ServerSystem.new_character_block_reason(player_id) -> String` | 새 훅(기본 `""`). 캐릭터가 있는 플레이어가 새 캐릭터를 만들어도 되는지. `SurvivalService`: 살아 있으면 `character_alive`, 죽었고 `died_at_action_time + respawn_delay_sec`이 지나지 않았으면 `respawn_wait` |
| `ServerSystem.on_character_started(world, player_id)` | 새 훅(기본 no-op). `start_new_character`가 월드 쪽 변경을 마친 뒤 부른다. `SurvivalService`가 여기서 생존 상태를 초기화하고 `player_respawned`를 낸다(예전에는 `SurvivalService`가 직접 했다. 자동 시작과 요청에 의한 시작이 같은 코드를 지난다) |
| `CharacterRules(settings, catalog)` | `check_request(raw_name, raw_appearance, raw_traits = [])`, `default_profile()`, `restore_profile(saved)`. `ServerWorld.character_rules`에 들어 있고 생성 화면도 같은 것을 쓴다 |

#### 접속과 월드 진입(`network_service.gd`의 변경)

P2-0 이후 동결된 `NetworkService`는 접속 핸드셰이크가 끝나면 무조건 다른 모든 peer에게 `_rpc_player_joined`를 보내고 모든 모듈의 `on_player_joined`를 불렀다. 캐릭터가 없는 접속자를 숨기려면 이 자리를 고칠 수밖에 없어 최소한으로 고쳤다.

| 변경 | 내용 |
|---|---|
| 핸드셰이크 끝 | 접속 스냅샷(`_rpc_join_accepted`)은 그대로 보낸다. `_rpc_player_joined` 방송, 모듈 `on_player_joined`, `player_joined` 시그널은 그 플레이어가 월드 안(`ServerWorld.is_online`)일 때만 한다 |
| 새 공개 헬퍼 `announce_player_entered(player_id)` | 접속해 있던 플레이어가 월드에 들어왔을 때(첫 캐릭터 생성) `CharacterNetModule`이 부른다. 핸드셰이크가 건너뛴 일을 한다: 모든 peer에게 `_rpc_player_joined`(본인 peer 포함. 본인의 접속 스냅샷에는 자기가 없었다), 모듈 `on_player_joined`, `player_joined` 시그널 |
| 퇴장 | 월드 안에 있던 플레이어의 퇴장만 다른 peer에게 `_rpc_player_left`로 알리고 서버의 `player_left` 시그널을 낸다. 모듈 `on_player_left`와 저장은 모든 퇴장에서 그대로 한다 |

모든 플레이어가 접속 순간 캐릭터를 갖는 호환 기본값에서는 동작이 달라지지 않는다. `NetModule.on_player_joined`의 뜻은 "peer가 핸드셰이크를 마쳤다"에서 "플레이어가 월드에 들어왔다"로 바뀌었다.

캐릭터 없는 접속자도 접속 스냅샷과 그 뒤의 방송(다른 플레이어의 위치, 좀비, 월드 아이템, 공개 이벤트)은 받는다. 만드는 즉시 월드가 보이게 하기 위해서이고, 받는 정보는 월드 안의 플레이어가 받는 공개 정보와 같다(docs/15 P2-169).

#### 네트워크 메시지(`CharacterNetModule`, 노드 이름 `CharacterNet`)

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_create_character(request_id: int, name: String, appearance: Dictionary, traits: Array[String])` | 0 reliable | 아래 "요청 검증" |
| S→요청자 | `_rpc_create_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |
| S→접속자 | `_rpc_character_rows(rows: Array)` | 0 reliable | 서버 발신만 수용. 행 256개 초과면 통째로 버리고, 행은 하나씩 검증해 잘못된 행만 버린다 |
| S→본인 | `_rpc_creation_state(can_create: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `reason` 길이, `can_create`일 때만 `reason`이 빈 문자열 |

요청에는 대상 플레이어 인자가 없다. 행위자는 보낸 peer의 플레이어다. 인자를 더 붙인 호출은 엔진이 거부한다(테스트로 고정).

```text
접속 조각(snapshot.modules.CharacterNet) = {
  schema_version: 1,
  characters: [row, ...],          # 월드 안의 모든 플레이어(본인이 월드 안이면 본인 포함)
  self: {can_create: bool, reason: String}   # 본인이 지금 캐릭터를 만들 수 있는지
}
row = {
  player_id: String,
  name: String,                    # 정리된 이름
  appearance: {slot_id: option_id},  # 모든 항목
  character_generation: int,       # 본인에게는 실제 값, 다른 사람에게는 0(설정으로 공개 가능)
  traits: [trait_id]               # 본인 행에만 있음
}
```

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 바뀌지 않고 `rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`가 int가 아님, `name`이 String이 아님, `appearance`가 Dictionary가 아니거나 키·값이 String이 아님, 특성 목록이 문자열 배열이 아님 | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `payload_too_large` | 이름이 64자 초과, 외형 항목이 64개 초과, 항목·선택지 ID가 64자 초과, 특성 32개 초과 또는 특성 ID가 48자 초과. 규칙 코드에 닿기 전에 걸러낸다 | 보냄 |
| 5 | `rate_limited` | peer별 토큰 버킷. 형식이 틀린 요청은 토큰을 쓰지 않는다 | 보냄 |
| 6 | `character_alive`, `respawn_wait` | 지금 만들 수 없는 상태 | 보냄 |
| 7 | `name_empty`, `name_too_short`, `name_too_long`, `name_bad_characters`, `name_banned` | 이름 규칙 | 보냄 |
| 8 | `appearance_too_large`, `unknown_appearance_slot`, `unknown_appearance_option`, `beard_not_allowed` | 외형 항목·선택지와 성별·수염 조합 | 보냄 |
| 9 | `trait_too_many`, `trait_unknown`, `trait_duplicate`, `trait_conflict`, `trait_points_negative` | 특성 선택(docs/14) | 보냄 |
| 10 | `name_taken` | 중복을 허용하지 않을 때 | 보냄 |

6~10은 정상 플레이에서도 생기므로 경고 로그 없이 횟수만 센다. 승인되면 서버는 복제를 먼저 하고 결과를 나중에 보낸다(같은 채널): 캐릭터 행 → 요청자의 생성 가능 상태 → 저장(`save_after_create`) → 결과 `(request_id, true, "")`. 첫 캐릭터면 행 앞에 `_rpc_player_joined`와 생존 공개 행(`SurvivalNet`)이 나간다. 죽은 뒤의 새 캐릭터면 생존 쪽 변화(`player_respawned`, 다시 살아남)는 `SurvivalNet`의 다음 틱에 나가므로 결과보다 한 틱 늦을 수 있다.

#### 복제와 정보 공개(ADR-009)

| 받는 쪽 | 받는 것 |
|---|---|
| 모든 접속자(캐릭터가 없는 접속자 포함) | 월드 안의 모든 플레이어의 캐릭터 행: 접속 조각, 플레이어가 월드에 들어올 때, 다음 캐릭터가 시작될 때(요청으로 만들었든 호환 기본값에서 저절로 시작했든. 모듈이 서버 틱마다 세대 번호를 비교한다) |
| 본인 | 자기 행의 실제 `character_generation`, 자기가 지금 만들 수 있는지와 그 사유(`_rpc_creation_state`: 접속 조각, 그리고 바뀔 때마다. 대기 시간의 끝은 시간으로 오므로 서버 틱마다 확인한다), 자기 요청의 결과 |
| 아무도 받지 않는 것 | 캐릭터가 없는 접속자의 존재(접속·퇴장 알림, 위치, 생존 행, 캐릭터 행 어디에도 없다) |

판단:

- **이름과 외형은 공개한다.** 캐릭터를 보면 보이는 것이므로 ADR-009의 "관찰 가능한 사실"이다. 거리·시야 제한은 없다(다른 공개 정보와 같다, P2-115).
- **세대 번호는 기본값에서 본인에게만 알린다**(`share_character_generation` false, 다른 사람의 행에는 0). "이 플레이어가 지금까지 몇 번 죽었는가"는 캐릭터를 봐서 알 수 있는 사실이 아니고, P2-T4의 결정(docs/15 P2-130)과 같다. 다른 플레이어는 같은 `player_id`의 이름·외형이 바뀌고 `player_respawned`가 오는 것으로 새 캐릭터임을 안다. 설정을 켜면 모든 접속자가 받는다. **[사용자 확인 필요]**(docs/15 P2-168. 작업 지시에는 "이름·외형·세대를 모든 접속자에게"와 "세대 공개 여부를 정하라"가 함께 있었다)
- 죽은 캐릭터의 이름은 새 캐릭터가 만들어질 때까지 그대로 보인다.

`ClientCharacterState`(권한 없는 미러): `has_character(id)`, `character_name(id)`, `appearance(id)`(사본), `character_generation(id)`(0 = 모름·비공개), `player_ids()`, `can_create_character()`, `creation_block_reason()`(접속 전에는 `not_joined`). 시그널 `changed`, `character_changed(player_id)`, `character_removed(player_id)`, `creation_state_changed(can_create, reason)`. 행 검증: 공통 키 네 개와 본인 행에만 허용하는 `traits`(docs/14)를 검사하고, `player_id` 길이, 이름(1~64자, 앞뒤 공백·연속 공백·제어 문자 없음), 외형이 **이 클라이언트의 외형 데이터**로 완전한 선택인지, 세대 ≥ 0. 이름의 허용 문자 범위는 클라이언트가 다시 검사하지 않는다(서버 설정이 기준). 서버와 클라이언트의 외형 데이터가 다르면 그 행은 버려진다(docs/15 P2-176).

#### `SurvivalNet`의 변경(§14.14)

캐릭터 없는 접속자의 접속 조각은 `{schema_version: 3, players: [...]}`로 `self`가 없다(예전에는 생존 상태가 없으면 빈 조각이었다). `ClientSurvivalState.apply_join`은 이 형식을 받아 다른 플레이어의 공개 행만 채우며, 그 목록에 본인이 있으면 거부한다. 본인의 공개 행과 본인 스냅샷은 캐릭터가 생긴 뒤에 온다(`on_player_joined`의 공개 행 방송, 주기적인 본인 스냅샷 비교). 스키마 버전은 3 그대로다(`self`가 있는 형식은 바뀌지 않았다).

#### 저장

- `players/<id>.json`의 현재 스키마는 v5다. v4에서 추가한 `character`는 `null` 또는 `{name: String, appearance: {slot_id: option_id}, traits: [trait_id]}`다. 특성이 없던 저장은 `traits`가 빠져도 된다. 세부 외형으로 만든 캐릭터는 선택 키 `look`(SurvivorLook 정수 문서)도 갖는다(아래 "세부 외형 저장", C안 3B). 현재 스키마 문서에 `character` 키가 없거나 형식이 틀리면(이름이 비었거나 64자 초과, 외형이 문자열 → 문자열 맵이 아님, 64개 초과) 그 플레이어 문서는 거부된다. 세대가 2 이상인데 `character`가 null이어도 거부된다.
- v3 → v4 마이그레이션(`SaveMigrations.player_v3_to_v4`): P2-T9 이전에 저장된 플레이어는 모두 월드에 캐릭터가 있었으므로 `{name: "생존자", appearance: {}}`를 넣는다. 빈 외형은 월드를 읽을 때 `CharacterRules.restore_profile`이 항목별 기본값으로 채운다. 그래서 이전 저장의 플레이어는 생성 화면 없이 바로 월드에 들어온다.
- v4 → v5에서 `SaveMigrations.player_v4_to_v5`는 `character.appearance.hair_style`만 이전한다. bob·ponytail·bun → long, medium → parted, curly → afro, bald → buzz. 캐릭터가 없으면 null을 유지한다. 키 ID는 그대로 두고 새 칸은 복구할 때 기본값으로 채운다.
- 저장된 이름은 이름 규칙이 나중에 바뀌어도 그대로 읽는다(저장을 못 읽게 만들지 않는다). 저장된 외형은 위 `restore_selection` 규칙으로 고친다. 이후 `restore_profile`에서 여성 캐릭터의 수염을 `none`으로 고칠 때 캐릭터 이름과 작업명을 경고에 남긴다.
- 캐릭터 생성은 결과를 보내기 전에 저장한다(`save_after_create`). P2-T4의 "새 캐릭터 시작은 다음 저장에 들어간다"는 요청으로 만든 캐릭터에는 해당하지 않는다(호환 기본값의 자동 시작은 그대로다).
- 캐릭터를 만들지 않고 나간 플레이어는 `character: null`로 저장되고, 다시 접속하면 생성부터 한다. 죽은 캐릭터로 저장된 플레이어는 재시작 뒤 남은 대기 시간이 지나야 만들 수 있다(§14.16의 행동 시각 기한).

#### 클라이언트(`scripts/presentation/`, `scenes/ui/character_creation_screen.tscn`)

- **성별과 수염**. `CharacterCreationModel`은 초기화와 직접 선택·순환 때 `AppearanceCatalog.has_disallowed_beard`로 조합을 확인한다. 여성을 선택하면 수염을 `none`으로 바꾸고 남성으로 돌아와도 이전 수염을 복원하지 않는다. 무작위는 `AppearanceCatalog.random_selection`을 쓴다. 화면은 모델의 `is_slot_visible`에 따라 줄을 숨기거나 보여 준다. 서버가 `beard_not_allowed`를 보내면 “여성 캐릭터는 수염을 선택할 수 없습니다.”라고 표시한다.
- **3D 미리보기**. 화면을 열면 `CharacterCreationPreview`가 `SubViewportContainer` 아래 독립 월드의 `SubViewport`를 만들고 `StyleAActor.create("person", "player_preview")`로 한 명을 배치한다. 현재 `actor_model_set`에 따라 실사 또는 Style A 인물을 사용한다. `sync_pose`로 정면 대기 동작을 시작하고 최초 표시와 선택 변경 때만 같은 인물에 `apply_appearance`를 호출한다. 드래그와 두 버튼은 인물의 Y축 회전만 바꾼다. 화면을 닫으면 뷰포트와 인물을 해제하고 다음에 열 때 모델에 남은 선택을 다시 적용한다. 옷·카메라·회전값은 docs/15 §40 PL-011~012를 따른다.
- **생성 화면**(`CharacterCreationScreen`, Control): 이름 입력, 항목마다 한 줄(항목 이름, 이전 ◀, 색 견본(색 항목만), 선택지 이름, 다음 ▶), 무작위 버튼, 만들기 버튼, 거부 사유 줄. 줄은 `CharacterNetModule.character_rules()`의 카탈로그에서 만들고 항목·선택지 문구는 데이터의 `display_name`이다. 확인하면 서버와 같은 `CharacterRules`로 먼저 검사해 틀린 이름은 보내지 않고 사유를 표시하며, 통과하면 `create_requested(이름, 외형 선택, 특성 목록)` 시그널만 낸다. 화면은 아무것도 결정하지 않는다.
- **언제 뜨나**: `ClientView`가 미러의 `can_create_character()`를 보고 연다(`CharacterCreationScreen.should_open`). 처음 접속했을 때와, 죽은 뒤 서버가 만들 수 있다고 알렸을 때다. 서버가 요청을 승인하면 함께 온 생성 가능 상태(false)로 닫힌다. `--character-name=`으로 시작한 세션에서는 뜨지 않는다. 다시 열릴 때 지난번의 이름과 선택이 남아 있다.
- **입력**: 화면이 떠 있는 동안 마우스 캡처를 풀고(`MOUSE_MODE_VISIBLE`), 이동·공격·사용·휴식·줍기 입력을 보내지 않는다(`ClientView.is_game_input_enabled()`).
- **월드 표시**: 플레이어마다 노드 `Player_<id>`(위치·방향) 아래에 `Body`(캡슐)와 `NameTag`(Label3D, 빌보드)를 둔다. `CharacterCapsuleLook.build`(순수 함수)가 외형 선택을 캡슐로 바꾼다: `capsule_color` 항목(상의 색) → 캡슐 색, `capsule_height` 항목(키) → 높이 배율, `capsule_radius` 항목(체형) → 반지름 배율, 높이는 반지름의 2배 이상으로 보정. 캡슐은 나머지 칸을 표시하지 않는다. Style A 모델은 피부색·머리 모양·머리색·하의 색도 표시하며, 새 머리 6종은 docs/15 PL-005에 따라 기존 부품으로 그린다. 이름은 캡슐 위에 표시하고 본인·다른 플레이어·죽은 캐릭터의 색이 다르다. 죽은 캡슐은 기존대로 어두운 색으로 눕고 이름은 남는다. 누워 쉬는 캡슐은 자기 색 그대로 눕는다. 캐릭터 행이 아직 없는 플레이어는 예전의 기본 캡슐(본인/타인 색)로 이름 없이 표시한다.
- 생존 HUD 첫 줄이 "이름 | 캐릭터 #N"이 됐다(이름을 모르면 예전대로 "캐릭터 #N").

#### 테스트

`tests/unit/character_rules_test.gd`(이름 정리·검증: 길이 경계, 글자 수 단위, 허용·금지 문자, 한글, 앞뒤·연속 공백, 이름 안의 제어 문자, 빈 이름, 거대한 이름, 허용 범위 설정, 금칙어 seam / 외형 정의 검증: 중복 ID, 기본값이 선택지에 없음, 종류·역할, 카탈로그의 중복·순서 / 선택 검증: 없는 항목·선택지, 빠진 항목, 타입 오류, 과도한 크기, 무작위 선택, 저장 복구 / 프로필 문서 / 기본 데이터와 설정 파일), `tests/unit/character_creation_test.gd`(서버 상태 모델: 호환 기본값과 생성 필수의 접속, 캐릭터 없는 플레이어의 이동·줍기·내려놓기·공격·소비·휴식 거부, 욕구, 월드 시계, 좀비, 발소리, 첫 캐릭터, 살아 있는 캐릭터의 거부, 거부된 요청 15종의 상태 불변, 사망 → 대기 전 거부 → 대기 뒤에도 자동 시작 없음 → 생성과 세대 증가, 사망 중 퇴장·재접속, 호환 기본값의 자동 시작과 프로필 유지, 이름 중복 설정, 캐릭터 없는 퇴장·재접속, 저장 → 재시작(`WorldPersistence`), 죽은 채 저장, 플레이어 파일 v5와 마이그레이션, 데이터가 바뀐 저장의 복구, 훅 기본값과 조립 없는 월드), `tests/integration/character_net_test.gd`(서버 1 + 클라이언트 2~3, 실제 ENet: 만들기 전에는 서로 보이지 않음 → 생성 뒤 서버·본인·상대가 같은 이름·외형, 늦게 접속한 클라이언트와 캐릭터 없는 퇴장·재접속, 사망 → 대기 → 다른 이름·외형으로 생성 → 모두에게 반영, 조작된 요청 21종과 인자를 더 붙인 호출·살아 있는 캐릭터·클라이언트가 보낸 서버 메시지, join 전 요청, 빈도 초과, 캐릭터 없는 플레이어의 이동·줍기·공격·휴식·내려놓기·소비, 저장 → 서버 재시작 → 재접속, 호환 기본값, 세대 공개 설정, 이름 중복 거부, 화면 없는 자동 생성과 거부 시 중단, RPC 구성, 미러의 페이로드 검증), `tests/unit/character_presentation_test.gd`(외형 → 캡슐, 생성 화면의 선택 모델, 거부 사유 문구, 화면이 뜨는 조건, HUD 이름 줄, 이름표 설정, `--character-name=` 인자), `tests/integration/character_creation_screen_test.gd`(headless: 생성 화면 씬 인스턴스화, 데이터에서 만든 항목 줄, 데이터에 추가한 항목의 줄, 이전·다음·무작위, 확인 시 페이로드, 틀린 이름은 나가지 않음, 서버 사유 표시 / 실제 클라이언트 세션(`GameBootstrap` + `ClientView`)과 실제 서버: 접속 뒤 화면이 뜨고 입력이 꺼짐 → 화면의 위젯으로 생성 → 캡슐 색·크기와 이름표 → 사망 뒤 화면이 다시 뜸 → 두 번째 캐릭터, `--character-name=` 세션), `tools/smoke_test.sh`(서버 1 + 클라이언트 2 프로세스: 두 플레이어가 캐릭터 없이 접속하고 `--character-name=`으로 만든다. 한 이름은 한글).

#### 세부 외형 정의(C안 3A, 2026-12-16, PROVISIONAL)

`SurvivorLook`(`scripts/domain/player/survivor_look.gd`)은 2단계 검토 창과 다음 단계의 생성 화면·서버가 함께 쓰는 세부 외형 정의다. 노드와 모델에 의존하지 않는다. 수치 26개(`SLIDERS`, 최솟값 −1 또는 0, 최댓값 1, 0.01 단위)와 선택 20개를 정의한다. 선택은 외모 기반 6개(`FEATURES`: 머리·눈썹·수염의 모양과 색)와 의상·장신구 14개(`OUTFIT`)로 나뉜다. 각 선택의 첫 선택지가 기본값이며 `SurvivorParts`가 키가 없을 때 보여 주는 값과 같다.

| 형태 | 모양 | 함수 |
|---|---|---|
| 문서(저장·요청용) | `{"sex": "male"\|"female", "base": {수치 키: 정수 −100..100(나이·주근깨·체지방·근육은 0..100), 외모 선택 키: 선택지 ID}, "outfit": {의상 키: 선택지 ID}}` | `default_document(sex)`, `check_document(raw)` |
| 값(모델 적용용) | `{수치 키: float, 선택 키: 선택지 ID}` (`SurvivorParts.apply`) | `from_values(sex, values)`, `to_values(document)`, `is_valid_value(key, value)` |

`check_document`는 엄격하다. 빠진 키는 기본값으로 채운다(P2-162). 모르는 키, 문자열이 아닌 키·선택지, 숫자가 아닌 수치, NaN·무한대, 범위 밖 값, 정수가 아닌 저장 수치는 거부한다. 잘못된 성별, 재킷(`outer` `original`)에 티셔츠가 아닌 상의, 여성의 수염도 거부한다. 거부 사유는 `bad_type`, `look_too_large`, `unknown_look_key`, `unknown_sex`, `unknown_look_option`, `look_value_out_of_range`, `jacket_needs_tee`, `beard_not_allowed`다. 마스크를 쓴 남성의 수염은 유효하다(마스크는 가리기만 한다). 수치는 정수로 저장해 JSON을 거쳐도 그대로 돌아온다. 의상 선택은 아이템을 지급하지 않는다.

3A에서는 저장 파일, RPC, `BuildInfo.PROTOCOL_VERSION`, 본편 생성 화면을 바꾸지 않았다. 저장과 복제는 여전히 위 13칸 `AppearanceCatalog`를 쓴다. 검토 창 `tests/capture_survivor_parts.gd`는 값 하나를 검사할 때(`_valid_value`)와 시작 설정을 정규화한 뒤(`apply_config`) 이 정의로 검증한다. 테스트는 `tests/unit/survivor_look_test.gd`다. 13칸과의 대응, 저장 버전, 전송 형식, 소유권 검증은 3B에서 정한다(docs/15 §41).

#### 세부 외형 저장(C안 3B, 2026-12-16, PROVISIONAL)

서버 도메인이 캐릭터를 만들고, 복사하고, 저장했다가 다시 불러올 때 `SurvivorLook` 문서를 그대로 지킨다. RPC, `BuildInfo.PROTOCOL_VERSION`, 본편 생성 화면, 복제 행은 바꾸지 않았다(3C).

- `CharacterProfile.look`: 검증을 마친 완전한 정수 문서이며, 세부 외형이 없는 캐릭터는 `{}`이다. 13칸 `appearance`와 따로 보존한다. `has_look()`. `create(name, appearance, traits, look)`와 `copy()`는 중첩 사전까지 깊이 복사한다. `to_dict()`는 세부 외형이 있을 때만 `"look"` 키를 쓰므로, 세부 외형이 없는 캐릭터의 문서는 예전 모양과 같다.
- 저장 버전: 플레이어 파일은 v5 그대로이고 새 마이그레이션은 없다. 특성(`traits`)을 추가했을 때와 같이 선택 키로 둔다. 예전 파일에는 키가 없을 뿐이다. 13칸에서 세부 외형을 만들어 내지 않는다. 표현할 수 없는 13칸 선택(예: 수염 `goatee`)도 13칸에 그대로 남는다.
- `CharacterProfile.validate_dict`는 `"look"`의 형태를 검사한다. 비어 있지 않은 객체로 항목이 3개 이하여야 하고, `sex`는 문자열, `base`와 `outfit`은 ID→ID 또는 숫자의 객체로 각각 64개 이하여야 하며, 모르는 최상위 키는 허용하지 않는다. 13칸의 `sex`와 다르면 플레이어 문서 전체를 거부한다(이중 필드 모순). 키와 선택지가 실제로 있는지는 여기서 보지 않는다. 데이터가 바뀌어도 파일을 읽을 수 있어야 하기 때문이다.
- `CharacterRules.check_request(name, appearance, traits, look = null)`: `null`이면 예전 요청과 같다(성공 이벤트 `"look": {}`). 검사 순서는 이름 → 13칸(수염 규칙 포함) → `SurvivorLook.check_document` → 성별 일치(`look_sex_mismatch`) → 특성이다. 성별을 생략한 세부 외형은 남성으로 읽으며, 13칸이 여성이면 거부한다(조용히 바꾸지 않는다). 거부하면 아무것도 만들지 않는다.
- `CharacterRules.restore_profile`: 저장된 세부 외형을 `check_document`로 다시 읽어 정수 문서로 돌려놓는다(JSON의 float → int). 지금 데이터로 받아들일 수 없는 세부 외형은 **저장된 그대로 두고** 경고를 남긴다. 기본값으로 바꾸지 않으며, 표시는 3C 이후에 정한다. 13칸에 `sex`가 없는 저장은 세부 외형의 성별을 받는다. `without_traits`(생성이 필요 없는 서버의 다음 캐릭터)는 세부 외형을 이어받는다.
- `ServerWorld.create_character(player_id, name, appearance, traits = [], look = null)`: 성공 이벤트에 `"look"`(사본)을 더했다. 이 이벤트는 네트워크로 보내지 않는다. 사망 뒤 다음 캐릭터는 새 요청의 세부 외형을 갖고, 요청에 없으면 `{}`이다. 의상 선택은 아이템을 만들지 않으며 지급·판정·사망 처리는 그대로다.

테스트: `tests/unit/survivor_look_persistence_test.gd`. 요청 호환, 완전한 정수 문서, 잘못된 세부 외형 16종과 검사 순서, 거부 시 파일 불변, 사본 독립성, 실제 `WorldPersistence` 저장 → 새 서버 → 로드(양 끝 수치, 두 성별, 전체 의상, 마스크 아래 수염, 13칸만 있는 캐릭터, 소지품 동일), v5·v4 기존 파일, 저장된 세부 외형의 형태 검사와 보존, 다음 캐릭터를 다룬다.

#### 세부 외형 전송(C안 3C, 2026-12-16, PROVISIONAL)

`BuildInfo.PROTOCOL_VERSION`을 29에서 30으로 올렸다. 서버와 클라이언트가 모두 30이어야 하며, 29인 클라이언트는 접속할 때 `protocol_mismatch`로 거부된다. 이름, 특성, 인벤토리 정책은 바꾸지 않았다.

- 요청: `_rpc_request_create_character(request_id, name, appearance, traits, look)`. 다섯 번째 인자는 `null`(13칸만 있는 예전 요청)이거나 SurvivorLook 문서다. `CharacterNetModule.validate_create_request(..., look)`가 서버에서 먼저 형태만 본다.
  - `bad_type`: 객체가 아니거나, 키가 문자열이 아니거나, `base`·`outfit`이 객체가 아니거나, 값이 문자열·숫자가 아닐 때.
  - `payload_too_large`: 최상위 항목이 3개를 넘거나, `base`·`outfit`이 각각 64개를 넘거나, ID가 64자를 넘을 때.

  내용은 3B의 `ServerWorld.create_character`가 검사한다. 호출자 소유권(보낸 접속자의 플레이어), 요청 빈도 제한, 결과 회신 순서는 그대로다. 클라이언트 API는 `request_create_character(name, appearance, traits = [], look = {})`이며, `{}`는 `null`로 보낸다.
- 행: 캐릭터에게 세부 외형이 있으면 행에 `"look"`(완전한 정수 문서)을 넣는다. 외형처럼 공개 정보이며, 특성은 여전히 본인 행에만 들어간다. `CharacterNetModule.sendable_look(profile)`은 지금 데이터로 `check_document`를 통과하고 13칸 성별과 같은 세부 외형만 돌려준다. 저장돼 있지만 오늘 검증을 통과하지 못하는 세부 외형은 저장 파일에 그대로 두고 행에서만 뺀다. 이 경우 클라이언트는 13칸 행을 받으므로 접속은 정상이다. 행은 예전처럼 접속 조각, 입장, 생성, 다음 캐릭터 시작 때만 보낸다(매 틱 보내지 않음).
- `ClientCharacterState`: `look(player_id)`는 깊은 사본이며, 세부 외형이 없거나 모르는 캐릭터는 `{}`이다. 행의 `look`은 `SurvivorLook.check_document` 결과와 똑같은 완전한 문서여야 하고, 성별이 그 행의 13칸 성별과 같아야 한다. 아니면 그 행 전체를 버린다. `look`이 없는 행은 이전 세부 외형을 지운다(다음 캐릭터에 남지 않음). 접속 조각 스키마는 1 그대로다(새 키는 프로토콜 30으로 구분한다).
- 화면 없는 클라이언트: `--character-look=<JSON 객체>`는 `--character-name=`과 함께만 쓴다. 이 경우 13칸 요청의 `sex`를 세부 외형의 성별로 채운다. 채우지 않으면 서버가 `look_sex_mismatch`로 거부하는데, 별도 프로세스 스모크에서 이 문제를 발견해 고쳤다.
- 본편 생성 화면(`client_view.gd`의 요청)과 렌더·모델은 바꾸지 않았다(3D).

테스트: `tests/integration/survivor_look_net_test.gd`(실제 ENet, 같은 프로세스의 서버 + 클라이언트 2~3개).
- 생성과 13칸 요청의 공존, 특성 비공개, 소지품 동일, 사본 독립성, 매 틱 전송 없음.
- 늦은 접속자의 접속 조각, 늦은 접속자와 본인의 재접속.
- 다음 캐릭터에 이전 세부 외형이 남지 않음.
- 잘못된 요청 11종이 아무것도 만들지 않음.
- 29 클라이언트 거부.
- 서버 재시작 후 일치, 오늘 받지 않는 저장 세부 외형은 전송하지 않고 저장은 유지.
- 미러 행 검증과 실행 인자.

#### 세부 외형 본편 연결(C안 3D, 2026-12-16, PROVISIONAL)

서버 규칙, 프로토콜(30), GLB, 셰이더는 바꾸지 않았다. 생성 화면과 월드 표시가 3C의 요청과 행을 쓴다.

- 생성 화면(`character_creation_screen.tscn/.gd`): 기본은 "생존자 외형"이다. "간단 외형"을 누르면 예전 13칸 줄과 13칸 모델로 돌아가며, 두 모드에서 성별을 공유한다.
  - 생존자 외형의 구성: 남성·여성 프리셋, 다섯 분류(얼굴·체형·머리·옷·장신구, `SurvivorLookLabels`), 26개 수치 슬라이더(−100~100 또는 0~100), 성별에 맞는 선택지(여성은 수염 줄이 없다).
  - "무작위"와 "초기화"는 지금 모드의 지금 성별에만 적용된다.
  - 옷 분류의 규칙과 안내: 상의를 고르면 겉옷을 벗는다. "고른 옷은 아이템으로 주어지지 않습니다."
  - 미리보기(`character_creation_preview.gd`)의 동작:
    - 같은 문서로 `SurvivorParts`를 만들어 정면 대기(호흡) 동작을 재생한다. 끌기와 버튼으로 돌리고, "얼굴 확대"와 "전신 보기"를 오간다.
    - 성별이나 모드가 바뀌면 각도를 유지한 채 이전 모델을 해제한다. 화면을 닫으면 뷰포트째 해제한다.
  - 창 폭이 패널의 최소 폭보다 좁으면 패널을 0.6배까지 줄인다(1024×600에서 클릭 확인).
  - 모델(`character_creation_model.gd`)의 동작:
    - 성별별 편집값을 따로 보관하고 13칸 `sex`를 세부 외형의 성별에 맞춘다.
    - 확정하면 `SurvivorLook.from_values(...).event.look`을 `check_request`와 `create_requested(name, appearance, traits, look)`에 넘긴다. 간단 외형이면 `{}`를 넘긴다.
    - 거부되면 이름, 특성, 세부 외형을 그대로 두고 다시 보낼 수 있다. 다음 캐릭터를 만들 때는 마지막 선택으로 열린다.
- 월드 표시(`client_view.gd`):
  - `ClientCharacterState.look(id)`가 있으면 `SurvivorParts`(`follow_clips()`)로, 없으면 예전 13칸 사람 모델로 그린다. 세부 외형은 캐릭터 변경 신호 때 한 번만 복사해 해시와 함께 보관하고, 행의 키(외형, 세대, 세부 외형 해시)가 바뀔 때만 다시 적용한다. 위치 갱신마다 다시 적용하지 않는다.
  - 모델 종류(13칸, 남성, 여성)가 바뀔 때만 actor를 바꾼다. 이전 actor는 떼어 해제하고 들고 있던 총 표시를 옮긴다. 플레이어가 나가면 캐시를 모두 지운다.
  - 남녀 모델 파일은 처음 읽는 데 0.6초 이상 걸린다. `ClientView`가 열릴 때 `SurvivorParts.read_ahead()`로 둘 다 다른 스레드에서 미리 읽기 시작하고, 한 번 읽은 모델은 게임이 끝날 때까지 보관한다. 창 없는 실행(headless)에서는 엔진의 가짜 렌더러가 여러 스레드의 메시 생성을 견디지 못해 그 자리에서 읽는다. 전용 서버는 `ClientView`가 없어 읽지 않는다.
  - yaw, 동작(`sync_pose`), 이름표 높이(`height_m()`), 건축 모드의 본인 반투명, 사망 시 어둡게 하기(`set_shade`, 피격 섬광과 공존), 대기(팔 간격)·웅크림 보정(`_on_clip_changed`)을 유지한다.
- 옷과 아이템: 외형에서 고른 옷은 표시 전용이다. 아이템, 장비 칸, 소유권을 만들지 않는다(L3A-08, L3B-06 유지). 입장 뒤 옷 교체와 소유권은 3E로 넘긴다.

테스트:
- `tests/unit/survivor_creation_model_test.gd`: 성별 연동, 성별별 편집, 잘못된 값과 수염·겉옷 규칙, 무작위 60회가 유효한지, 보내는 문서, 한글 라벨.
- `tests/integration/survivor_creation_test.gd`:
  - 화면 조작이 미리보기에 반영된다.
  - 확정과 거부 뒤의 재시도, 13칸 경로, 좁은 창.
  - 실제 ENet 세션의 흐름: 다른 플레이어와 본인이 생성한 모습이 미리보기와 같다. 매 틱 재적용하지 않는다. yaw, 건축 반투명, 사망, 13칸 다음 캐릭터, 남성 다음 캐릭터 순서로 이전 모델이 해제되고, 퇴장하면 캐시가 지워진다.
- 창 캡처 도구: `tests/capture_survivor_creation.gd`(생성 화면), `tests/capture_survivor_ingame.gd`(접속 후 앞뒤).
  - 2026-12-16 보완: `capture_survivor_ingame.gd`는 실행 인자 없이 실제 생성 화면 위젯으로 만들고, 만들기 버튼을 실제로 클릭한다. 이후 월드 표시, 서버 재시작, 재접속까지 같은 입력으로 확인한다(`ZSS_CAPTURE_MODE=ui|reconnect`).
  - 미리보기의 46개 값, 받은 세부 외형, 월드 모델 값, 보이는 부품을 단계마다 JSON 줄로 남긴다. 근접 사진은 같은 월드를 별도 SubViewport로 찍으며, 게임 카메라와 규칙은 바꾸지 않는다.
- 미리보기 조명(2026-12-16 보완):
  - 그림자 범위를 6 m로 줄이고 직교 방식으로 바꿨다. 큰 그림자 텍셀 때문에 생기던 격자를 없앴다.
  - 주광을 −20°로 낮췄다. 모자 챙 그림자의 경계가 눈 밑을 지나가며 생기던 거친 띠를 이마 쪽으로 올렸다.
  - 그림자 없는 정면 보조광(0.45)으로 눈과 얼굴을 밝혔다.
  - 얼굴 확대는 폭 기준(KEEP_WIDTH, 수평 8.5°, 약 0.38 m)으로 맞춰 등산 모자 챙까지 들어오게 했다.

#### 추가 착용(C안 3E-1, 2026-12-16, 서버 도메인과 저장)

사용자 결정(2026-12-16): “시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체”. docs/15 L3A-08·L3B-06·L3D-07을 이 결정으로 닫는다. 임시 가정은 docs/15 §45 L3E-01~L3E-08.

- 기본 복장: 생성 때의 `CharacterProfile.look`이다. 이 값은 바뀌지 않는다. 시작 의상과 장신구는 아이템을 만들지 않고 인벤토리 칸도 쓰지 않는다. 시작 인벤토리는 그대로다.
- 정의:
  - `WearableDefinition`(`resources/definitions/wearables/*.tres`)은 `item_definition_id`, `slot`, `option` 세 값을 가진다.
    - `slot`은 `SurvivorLook.OUTFIT`에서 색 키를 뺀 12개 중 하나다.
    - `option`은 그 키의 선택지다. `none`·`base`는 쓸 수 없다.
  - `WearableCatalog`는 `MeleeWeaponCatalog`처럼 아이템 정의 id로 찾는다.
    - `CompositionConfig.wearables`에 들어간다.
    - `validate_against(items)`는 아이템이 있는지와 `max_stack` 1인지를 확인한다.
  - 아이템 정의 25개(`wear_*`)는 12개 부위의 모든 의류 선택지에 하나씩 대응한다. 보너스·무게·칸 변화는 없다. 루트 표에 넣지 않아 맵 배치는 바뀌지 않는다.
- `WardrobeService`(시스템 id `wardrobe`, `TraitService` 다음에 등록):
  - 착용은 부위별로 그 캐릭터가 지금 자기 인벤토리에 든 실제 `item_instance_id`를 참조하는 것이다. 아이템은 원래 칸에 그대로 있다.
  - API:
    - `try_wear(player_id, item_instance_id)`: 같은 부위를 입고 있으면 참조만 교체한다.
    - `try_take_off(player_id, slot)`
    - `try_restore_start(player_id)`
    - `worn_items(player_id)`
    - `display_look(player_id)`
    - 정적 함수 `compose_look(base, worn_options)`
  - 성공 이벤트: `wearable_worn` {player_id, slot, item_instance_id, replaced_item_instance_id, also_removed, look}, `wearables_removed` {player_id, removed, look}.
  - 거부 사유: `unknown_player`, `no_detailed_look`(13칸만 있는 캐릭터), `player_action_block_reason`의 사유(`player_dead` 등), `unknown_item`, `item_not_in_inventory`(다른 사람의 것, 땅에 있는 것), `not_wearable`, `already_worn`, `jacket_needs_tee`, `unknown_slot`, `nothing_worn`. 거부하면 아무것도 바뀌지 않는다.
  - 표시 외형은 기본 외형 위에 입은 선택지만 덮은 것이다. 색·몸·다른 부위는 기본 그대로다.
  - 재킷 규칙(L3A-05와 같다):
    - 재킷은 보이는 상의가 티셔츠일 때만 입을 수 있다.
    - 티셔츠가 아닌 상의를 입으면, 입고 있던 재킷 참조는 같이 벗고 기본 재킷은 표시만 가린다.
    - 그 상의를 벗으면 원래대로 돌아온다.
    - 입은 티셔츠를 벗어 기본 상의가 티셔츠가 아니게 되면, 입은 재킷도 함께 벗는다.
- 인벤토리 연동:
  - `ServerComposition`이 `InventoryService.transaction_committed`를 `on_inventory_transaction`에 잇는다.
  - 버리기·거래(`exchange_items`)·보관(`transfer_item`)·제거·사망 시 내려놓기 등 어떤 거래로든 착용 아이템이 착용자의 인벤토리를 떠나면, 그 참조를 즉시 지우고 기본으로 돌아간다.
  - 다시 주워도 저절로 입지 않는다. 받은 사람도 저절로 입지 않는다.
  - 사망하면 기존 규칙대로 소지품이 한 번만 떨어진다(입던 것 포함). 새 캐릭터는 `on_character_started`에서 참조를 지운다.
- 저장: `players/<id>.json`의 `systems.wardrobe` = {schema_version 1, character_generation, worn: {slot: item_instance_id}}.
  - 입은 것이 없으면 조각이 없다. 그래서 이전 파일은 그대로이고, 플레이어 파일 v5와 13칸 전용 경로도 바뀌지 않는다.
  - 불러올 때 조각 모양이 틀리면 오류다.
  - 다른 세대의 조각이나, 그 캐릭터가 들고 있지 않은 아이템(다른 사람 소유, 없음, 땅에 있음)·의류가 아닌 것·부위가 틀린 것·재킷 규칙 위반을 가리키는 참조는 경고만 남기고 버린다. 아이템을 만들거나 복제하지 않는다.
- 3E-2로 넘긴 것: 네트워크 요청과 복제(표시 외형을 다른 클라이언트에 보내는 것, 프로토콜 30 유지), UI, 실제 획득 경로(루트 표·상점). 지금 클라이언트는 기본 외형만 그린다. → 아래 "추가 착용(C안 3E-2)"에서 구현했다.
- 테스트: `tests/unit/wardrobe_test.gd`가 다음을 확인한다.
  - 정의 전수와 기본 조립 검증
  - 남녀, 시작 인벤토리 불변
  - 다른 사람·땅·비의류·잘못된 요청, 같은 종류 다른 ID 교체
  - 재킷 규칙
  - 사망한 캐릭터의 착용 거부
  - 버리기·다시 줍기·거래·보관·제거
  - 사망 한 번 낙하와 세대교체
  - 실제 WorldPersistence 저장·재시작·재접속
  - 잘못된 저장 참조와 깨진 조각

#### 추가 착용(C안 3E-2, 2026-12-16, 요청·복제·UI·획득)

같은 사용자 결정(“시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체”)을 실제 클라이언트에 잇는다. 임시 가정은 docs/15 §45 L3E-09~L3E-12. `BuildInfo.PROTOCOL_VERSION` 31(이 브랜치의 30에서 한 번 올림).

- RPC(`CharacterNetModule`, 채널 0, reliable):

  | RPC | 방향 | 인자 | 뜻 |
  |---|---|---|---|
  | `_rpc_request_wardrobe` | 클라이언트 → 서버(any_peer) | request_id:int, action:String, target | "wear"(target = item_instance_id), "take_off"(target = 부위), "restore_start"(target = "") |
  | `_rpc_wardrobe_result` | 서버 → 요청자(authority) | request_id:int, ok:bool, reason:String | 요청 하나에 답 하나. ok이면 reason은 "" |

- 서버 확인 순서: 입장한 peer인지(`not_joined`) → 모양(`validate_wardrobe_request`: 타입 `bad_type`, request_id ≥ 0 `bad_sequence`, 알려진 action `bad_action`, target 64자 이하 `payload_too_large`, restore_start의 빈 target·나머지의 비지 않은 target `bad_action`) → 빈도(`CharacterSettings.wardrobe_intent_rate_per_sec`/`_burst`, `rate_limited`) → `WardrobeService`의 규칙(소유권·부위·상태·재킷·사망은 3E-1 그대로). 행위자는 언제나 보낸 peer의 플레이어다. 다른 사람이나 효과를 인자로 고를 수 없다. 사용할 수 없는 request_id(음수·정수 아님)에는 답하지 않는다. 거부는 모두 `count_rejection`에 센다.
- 저장: 받아들인 요청 뒤에 `network.persist("wardrobe_changed")`(`CharacterSettings.save_after_wardrobe`, 기본 켬). 버리기·거래·보관·사망은 원래 저장 경로를 따른다.
- 복제(`ClientCharacterState` 행):
  - "look"은 상세 외형 캐릭터에서만 보내며 값은 `WardrobeService.display_look`(기본 외형 위에 입은 선택지만 덮은 것)이다. 13칸 캐릭터의 행은 예전 그대로 look이 없다.
  - "worn" {부위: item_instance_id}는 본인 행(traits가 있는 행)에만, 입은 것이 있을 때만 붙는다. 다른 플레이어는 어떤 인스턴스를 입었는지 모른다. 클라이언트는 남의 행이나 look 없는 행의 worn, 모르는 부위, 빈 맵, 64자 넘는 id를 거부한다.
  - 다시 보내는 때: `WardrobeService.worn_changed`(입기·벗기·복원, 그리고 버리기·거래·보관·제거·사망으로 인한 자동 해제)마다 접속 중인 플레이어의 행만. 매 틱 보내지 않는다. 늦은 입장·재접속은 입장 묶음에 현재 행이 들어 있다. 다음 세대 캐릭터는 아무것도 입지 않은 행으로 시작한다.
- 클라이언트 API: `request_wear(item_id)`, `request_take_off(slot)`, `request_restore_start()`(각각 request id 또는 `NO_REQUEST`), 신호 `wardrobe_result(request_id, action, ok, reason)`, `ClientCharacterState.own_worn()`.
- UI(`ClientView`, 게임 입력이 열려 있을 때만):
  - 키: 입기·벗기 `[`(`wear_toggle_key`), 기본 복장으로 `]`(`wear_restore_key`), 항목 묶음. 모든 글자 키가 이미 쓰여 있어 기호 키를 골랐다(L3E-11). 설정 화면에서 바꿀 수 있고 다른 키와 겹치면 거부된다. 연속 누름은 `wear_min_interval_sec`(0.25초)로 거른다.
  - `[`는 인벤토리 커서가 가리킨 묶음을 입는다. 이미 입은 것이면 그 부위를 벗는다. 옷이 아니거나 고른 것이 없으면 요청을 보내지 않고 알림만 띄운다. `]`는 입은 것이 없으면 알림만 띄운다.
  - 소지품 목록에서 입은 아이템 뒤에 " [착용 중]"이 붙는다. 옷을 들고 있거나 입고 있을 때만 "옷: 입기·벗기 [ 키 / 기본 복장 ] 키" 한 줄이 보인다(2026-12-17: 기본 키가 대괄호라 괄호로 감싸지 않는다. 설정에서 키를 바꾸면 바뀐 키 이름이 바로 나온다). 서버 답은 결과 줄에 한국어로 나온다(예: "옷을 입었습니다", "입기 거부: 재킷은 티셔츠 위에만 입을 수 있습니다").
  - 시작 복장은 장비칸이나 아이템을 만들지 않는다. 화면은 서버가 보낸 look만 그린다.
- 획득 경로(L3E-10): 새 하위 표 `wear_household`(25개, 가중치 각 1, 수량 1, 빈칸 0)를 실제 맵 원형이 쓰는 `dev_house`(주거지: cottage·family_house·large_house·farmhouse·starter_house)와 `dev_store`(corner_store, 슈퍼마켓 특별 표) 하위 표에 가중치 1로 더했다. 기존 항목·가중치·수량과 다른 표는 그대로이며, 이미 만든 보관함은 다시 만들지 않는다. 시작 지급은 없다.
- 테스트:
  - `tests/integration/wardrobe_net_test.gd`(ENet 서버+클라이언트 2~3): 보관함 `wear_household`에서 찾아 꺼내기 → 입기 → 같은 부위 교체 → 벗기 → 기본 복원, 상대에게는 look만·worn 없음, 무변화 시 재전송 없음, 늦은 입장·재접속, 버리기·보관·사망 자동 해제와 다음 캐릭터, 규칙 거부 6종·잘못된 모양 7종·남의 모자 벗기기 시도, 입장 전 요청·빈도 제한, 착용한 채 저장 → 서버 재시작 → 재접속, 순수 모양 검사와 미러 거부.
  - `tests/integration/wardrobe_view_test.gd`(실제 GameBootstrap 세션): 키로 입기·교체·벗기·복원, HUD 표시, 결과·알림 문구, 비의류에는 요청 없음, 설정 화면이 열려 있으면 입력 차단.
  - `tests/unit/wardrobe_presentation_test.gd`: 루트 표 경로와 기존 가중치 보존, 25종 모두 나옴, 키·문구.
- 실제 창 촬영: `build/parts/wardrobe3e2/run_wardrobe.sh`(Git Bash, `GODOT` 지정)가 `tests/capture_wardrobe_seed.gd`로 저장을 준비하고(서버 규칙으로 캐릭터와 옷 5개), 실제 헤드리스 서버와 실제 창(`tests/capture_wardrobe_ingame.gd`, InputMap 키 이벤트)을 띄운다. 결과는 `build/parts/wardrobe3e2/<시각>/wardrobe-<단계>-window.png`·`-close.png`와 `wardrobe.jsonl`이다.

#### 자라는 머리와 오염(C안 4단계, 2026-12-17, 서버 상태·저장·복제·표시)

사용자 결정(2026-12-17): “게임 속 생존 시간에 따라 조금씩 자라고, 다듬으면 원래 길이로 복원”, “먼지와 흙은 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐”. 임시 가정은 docs/15 §46 L4-01~L4-09. `BuildInfo.PROTOCOL_VERSION` 32(31에서 한 번 올림).

- 서버 도메인 `GroomingService`(시스템 id "grooming", 생존 시스템과 옷 시스템 뒤에 등록):
  - 상세 외형이 있고 살아 있으며 접속 중인 캐릭터만 달력 시간(`world_delta`)을 센다. 머리·남성 수염·먼지가 `CharacterSettings.grooming_hair/beard/soil_full_world_sec`까지 자라고 멈춘다. 죽은 동안과 미접속 중에는 진행하지 않는다. 다음 캐릭터(`on_character_started`)는 다듬고 씻은 상태로 시작한다. 큰 틱과 작은 틱의 결과가 같도록 밀리초 정수로 누적한다.
  - 혈흔은 생존 시스템의 상처(`PlayerVitals.injuries`)를 읽기만 한다. 부위의 마지막 출혈이 멎는 순간(`SurvivalService.stop_bleeding` 성공 때 내부 신호 `bleeding_stopped(player_id, body_part)`, 상처 세부는 싣지 않음) 그 부위에 신선한 혈흔(0 ms)이 생기고, 다음 틱부터 `grooming_blood_fade_world_sec` 동안 같은 생존 시간으로 4단계 옅어진다. 그래서 지혈 직후 다음 틱 전에 저장·퇴장·재시작해도, 부상과 지혈이 한 틱 안에 일어나거나 접속 직후 첫 틱 전에 지혈해도 혈흔이 남는다(2026-12-17 조정자 검토 후속). 같은 부위에 다른 출혈 상처가 남아 있으면 아직 마르지 않는다. 다시 피가 나면 진한 피로 돌아가고 멎은 뒤 처음부터 다시 옅어진다. 상처·출혈·체력·감염·판정은 바꾸지 않는다.
  - `try_trim`(머리와 수염을 시작 길이로), `try_wash`(먼지·흙만). 실패 사유: `unknown_player`, `no_detailed_look`, `player_action_block_reason`(사망·휴식), `too_soon`(`grooming_cooldown_sec`), `nothing_to_trim`, `nothing_to_wash`(보이는 단계가 0이면 "없음": 안내 줄의 표시 조건과 같다). 시작 외형(`CharacterProfile.look`)과 입은 옷은 건드리지 않으므로 옷 교체·기본 복원이 상태를 지우지 않는다.
  - 저장: 플레이어별 선택 조각 `{schema_version: 1, character_generation, hair_ms, beard_ms, soil_ms, blood: {부위 이름: 지혈 뒤 경과 ms}}`. 깨끗하면 조각이 없다(예전 파일과 같다). 모양이 틀린 조각은 오류, 다른 세대의 조각은 경고 후 버린다. 상한보다 긴 값은 상한으로 줄인다.
- 보이는 값 `SurvivorGrooming`(서버·클라이언트 공용): `{hair 0~20, beard 0~20, soil 0~10, marks: 부위 10개(BodyPart 순서)}`, 깨끗하면 `{}`. mark는 -2 닫힌 상처, -1 멍, 0 없음, 1~4 마르는 혈흔(4가 가장 진함), 5 출혈 중. 시간·상처 id·원인·심각도·감염·생존 수치·장비 id는 들어가지 않는다.
- 네트워크(`CharacterNetModule`): 옷 요청 RPC `_rpc_request_wardrobe`가 action "trim"·"wash"(target "")도 받는다. 확인 순서와 빈도 제한·결과 RPC·거부 집계는 옷 요청과 같고, 규칙은 `GroomingService`가 정한다. 받아들이면 `network.persist("groomed")`. 행에는 look이 있을 때만, 보일 것이 있을 때만 "grooming"이 붙고 모든 시청자에게 같은 값이 간다. `GroomingService.visible_changed`(보이는 단계가 바뀔 때만)마다 접속 중인 플레이어의 행을 다시 보낸다. 매 틱 보내지 않는다. 늦은 입장·재접속은 입장 묶음에 있다. 클라이언트는 look 없는 행의 grooming, 빈 문서, 범위 밖 값을 거부한다(`ClientCharacterState.grooming(player_id)`).
- 표시(`SurvivorParts.set_look(values, wear)`, `ClientView`는 look과 wear의 해시가 바뀔 때만 적용):
  - `hair_growth`: 원래 머리(original)는 모자가 없을 때만 `hair_original`에, 긴 머리(long)는 `hair_long`에만(모자를 써도 끝은 자람). 짧은 머리(crop)는 `hair_original`의 성장 키를 쓰지 않고 `trim`이 1에서 0.35까지 줄어든다.
  - `beard_growth`: 고른 수염의 키에 0~1. 수염 없는 남성은 자라면 `beard_stubble`을 보이고 키를 -1(길이 0)에서 1까지 올린다. 마스크를 쓰면 숨긴다. 여성은 없다.
  - 셰이더(`survivor_detail.gdshader`, 조정자 제작): `wear_surface` 1 피부(face, arm_original, hands, wrist_bridge, body_forearm, neck_liner, body_shin), 2 천·신발·장갑(outer_original, top_tee, top_hoodie, top_base, top_hood, bottom_original, bottom_shorts, bottom_base, ankle_bridge, waist_bridge, shoes_original, shoes_sneakers, gloves_half, gloves_work), 그 밖 0. `soil`, `marks_upper`(머리·몸통·왼팔·오른팔), `marks_limbs`(왼손·오른손·왼다리·오른다리), `marks_feet`(왼발·오른발)에 -2·-1·0·(0,1]·2를 넣는다. 먼지도 상처도 없으면 예전처럼 재질을 바꾸지 않고(null 또는 예전 셰이더 재질), 캐시된 재질은 매번 이 값들을 0으로 되돌린다.
- UI: 다듬기 `;`(`trim_key`), 씻기 `'`(`wash_key`), 항목 묶음, 설정 화면에서 변경 가능. 자랐거나 더러울 때만 소지품 목록에 "몸단장: 다듬기 ; 키 / 씻기 ' 키"가 보이고, 서버 답은 결과 줄에 한국어로 나온다(예: "원래 길이로 다듬었습니다", "씻기 거부: 씻을 먼지나 흙이 없습니다").
- 테스트: `tests/unit/grooming_service_test.gd`(시간 경계·큰 틱과 작은 틱·사망과 미접속 정지·다음 캐릭터·다듬기와 씻기·중복 상처와 혈흔 단계·재출혈·비공개 값·저장 재시작·잘못된 조각·단계 없이 지혈 직후 저장·퇴장·재시작·재접속·접속 직후 지혈·같은 부위 복수 상처와 즉시 재출혈), `tests/unit/survivor_grooming_parts_test.gd`(실제 GLB의 성장 키·셰이더 값과 초기화·한국어 문구와 키), `tests/integration/grooming_net_test.gd`(ENet 2~3인: 복제·늦은 입장·다듬기와 씻기·잘못된 요청·쿨다운·변경 때만 전송·저장 재시작 재접속·다음 캐릭터). `tests/unit/survivor_parts_test.gd`의 모든 키 검사는 성장 없음이면 두 성장 키가 0인지 확인한다.

#### 감염 사망자의 상세 외형 좀비(C안 5단계, 2026-12-18, 서버·저장·복제·표시)

사용자 결정: “그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야”, “텍스처만”, 신원은 “알아봐도 된다”. 임시 가정은 docs/15 §47 L5-01~L5-06. `BuildInfo.PROTOCOL_VERSION` 33(32에서 올림).

- 사망 직전 신호: `SurvivalService.player_dying(world, player_id, cause, infection_stage)`(서버 내부, 네트워크로 보내지 않음). `_mark_dead`가 휴식을 끝낸 뒤, 소지품을 내려놓기(`_leave_belongings`) 전에 보낸다. 그다음 순서(소지품, `player_died`, 좀비 생성)는 그대로다.
- `WardrobeService.on_player_dying`: 그 순간의 `display_look`을 메모리에만 얼려 둔다. 죽어 있는 동안 `display_look`은 이 사본을 돌려주므로, 입은 옷이 바닥으로 떨어져도 시체가 기본 옷으로 바뀌어 보이지 않는다. `on_character_started`(다음 캐릭터)에서 지운다. 저장하지 않는다(재시작 뒤 죽은 플레이어는 접속하지 않은 상태라 보이지 않는다).
- `ZombieService.detail_look_source: Callable`(조립에서 주입): 감염으로 죽은 플레이어의 좀비를 만들 때 `{detail: wardrobe.display_look(id), wear: grooming.visible_document(id)}`를 읽어 `ZombieLook.inherited(..., origin player, detail, wear)`에 넘긴다. 사본을 깊이 복사해 좀비가 따로 갖는다. 늦은 생성(좀비 단계 안의 사망)도 그 사본을 쓴다. 이후 다음 캐릭터, 옷 줍기·입기, 머리 자람과 무관하다. 생성 조건, 상처, 시체, 소지품과 소유는 바뀌지 않으며 아이템은 복사하지 않는다.
- `ZombieLook`: 선택 키 `detail`과 `wear`는 항상 함께 있고 `origin`이 player일 때만 있다. `valid_detail`은 `SurvivorLook.check_document`를 통과한 같은 정수 문서인지, `SurvivorGrooming.is_valid`인지, 13칸 성별과 같은지, 여성의 수염 단계가 0인지 본다. 생성 때 틀리면 오류 로그를 남기고 13칸 외형만 쓴다. 이름, ID, 특성, 수치, 상처 원본, 감염 단계, 시간은 들어가지 않는다. 보이는 혈흔 단계(`marks`)는 살아 있을 때도 모두에게 보이던 공개 값이라 그대로 담긴다(치명상 부위가 출혈 5로 보인다).
- 저장: 좀비 문서의 `look`에 그대로 들어간다. `ZombieLook.restore`는 JSON의 정수 꼴 실수를 정수로 되돌린다. 틀린 `detail`이나 player가 아닌 출처는 둘 다 버리고(경고), 13칸과 성별이 다르면 둘 다 버리고, 틀린 `wear`만 `{}`로 바꾼다. 예전 저장과 13칸·NPC·일반 좀비는 그대로 읽는다.
- 네트워크(`ZombieNetModule`): 접속 조각 `looks`, `zombie_spawned.look`, `zombie_entered.look`에만 싣는다(매 틱 보내지 않음). 보낼 때 `look.duplicate(true)`. 클라이언트 `ZombieNetProtocol.valid_look`이 위 규칙(정수만, 크기, 성별, 여성 수염, 단계 범위)을 다시 보고 틀린 이벤트 전체를 거부한다.
- 표시(`ClientView`): `detail`이 있는 좀비는 `SurvivorParts.create(sex)` 후 `turn_into_zombie(zombie_id)`로 같은 남녀 모델을 쓴다(키·체형·옷·모자·마스크·수염 보정·단계는 `set_look(SurvivorLook.to_values(detail), wear)`). 좀비 동작 9개, 공격 시점, 쓰러짐, 죽음 음영, 러너, 보임, 이름 없음은 기존 좀비와 같고 사람 대기 보정은 쓰지 않는다. 적용은 `[look, runner, dead]`의 해시가 바뀔 때만 한다. 모델이 없거나 동작이 빠지면 오류 로그 뒤 기존 모듈형 좀비로 그린다. 제거할 때 캐시 두 개(`_zombie_parts`, `_zombie_detail_keys`)도 지운다.
- 셰이더(`survivor_detail.gdshader`, 조정자 제작): 변한 몸은 `turned_pattern` = `ModularZombieLook.pattern_for(zombie_id)`의 a/b/c → 1/2/3(살아 있으면 0). 피부·천 부위는 더러움이 없어도 `wear_surface` 1/2를 채운다. `eyes`는 `turned_eyes`, `hair_original`은 `turned_scalp`와 얼굴과 같은 `skin_gain`을 받는다. `turned_runner`는 죽지 않은 러너만. 살아 있는 모델의 이른 반환과 캐시는 그대로다.
- 테스트: `tests/unit/player_zombie_detail_test.gd`(문서와 깊은 복사, 잘못된 문서 17종, JSON 복원과 손상 복구, 서버 감염 사망·아이템 1개 낙하·시체 외형, 다음 캐릭터·모자 줍기·성장 무관, 비감염 사망과 13칸, 여성·늦은 생성·상한 거부, 저장 재시작), `tests/integration/player_zombie_detail_net_test.gd`(ENet 3인: 생성·늦은 입장·재접속, zombie_added 시점, 비공개 값, 위조 거부, ClientView 모델·키·부위·셰이더·재적용 없음·러너·죽음 음영·일반 좀비·제거). `wardrobe_net_test`의 사망 검사는 “죽은 몸은 입은 모습을 유지”로 바뀌었다.

#### 시체가 일어남과 이름표(C안 5b, 2026-12-18)

사용자 결정: “시체가 일어나게하고 죽으면 이름표는 얎더지게”(없어지게)(docs/15 §47 L5-02 확정). `BuildInfo.PROTOCOL_VERSION` 34, `SurvivalNetModule`/`ClientSurvivalState.SCHEMA_VERSION` 4, `PlayerVitals.SCHEMA_VERSION` 5.

- 서버: `ZombieService.player_zombie_spawned(player_id, character_generation, zombie_id)`는 플레이어 좀비 생성이 **성공한 뒤에만** 나온다(생성 실패면 시체가 남는다). 조립에서 `SurvivalService.mark_body_risen(player_id, character_generation)`에 연결한다. 그 사이 다음 캐릭터를 시작했으면(세대가 다르면) 아무것도 바꾸지 않는다. 이 함수는 죽어 있고 아직 일어나지 않은 플레이어만 `PlayerVitals.body_risen = true`로 바꾸고 `player_body_rose {player_id, world_time}`을 쌓는다. 다음 캐릭터(`on_character_started`)에서 false로 돌린다. `is_body_risen(player_id)`는 죽어 있을 때만 참이다.
- 저장: 생존 조각 v5에 `body_risen`(bool). v4 이하와 키가 없는 v5는 false. 살아 있는데 true이거나 bool이 아니면 조각을 거부한다.
- 네트워크(`SurvivalNetModule`): 공개 상태 행(접속 조각·입장 알림)에 `body_risen`. `player_body_rose`는 본인 이벤트와 공개 이벤트 모두 `{scope, event_type, player_id, world_time}`으로 보낸다(채널 0, 사망 이벤트 다음). 클라이언트는 행의 키가 정확한지, 살아 있는데 true가 아닌지 검사하고, 이벤트는 그 플레이어가 죽어 있을 때만 적용한다. 살아나면 지운다. 좀비 ID와 플레이어의 연결은 여전히 서버 로그에만 있다.
- 표시(`ClientView._player_shown`): 일어난 몸은 시야와 관계없이 그리지 않는다(본인 포함). 이름표는 `alive`일 때만 보인다. 좀비 없이 죽은 몸은 이름표 없이 그대로 눕는다.
- 사람과 좀비의 교대(zombie-smooth, 2026-12-21): 서버는 한 틱에 좀비 생성 → 사망·`player_body_rose` 순서로 보내고 둘 다 채널 0이지만, ENet의 전송량 조절이 낮아지면 한 틱의 메시지가 여러 프레임에 나뉘어 도착한다. 그래서 `zombie_spawned`로 온 사람 출신 좀비(외모의 `origin`이 `player`·`npc`)는 `ZombieRiseHold`가 그리지 않고 두었다가, 같은 출신의 사람이 화면에서 사라지는 그 메시지(`player_body_rose`, `npc_left`)를 적용할 때 가장 가까운 하나를 그린다. 누구였는지는 새로 알리지 않는다(ADR-009). 좀비가 죽거나 `zombie_rise_hold_max_sec`(docs/15 ZS-01)이 지나도 그린다. `zombie_entered`와 접속 조각의 좀비는 기다리지 않는다. 같은 틱에 생겼다 없어진 보관함(바로 일어난 사람의 시체)은 `ContainerNetModule`이 아예 보내지 않는다. 테스트 `tests/integration/rise_view_test.gd`(실제 ENet, 그리는 프레임마다 확인, 나뉜 도착 포함), `tests/unit/zombie_rise_hold_test.gd`.
- 쓰러짐 → 누움 → 일어남(zombie-rise, 2026-12-21): 죽은 플레이어의 시체 보관함이 오면 그 플레이어 자신의 그림은 숨고 시체가 대신 그려진다. 죽은 사람의 그림이 넘어지는 중이면 시체가 같은 자세와 어둡기에서 그 동작을 이어받고(`ClientView._start_body_fall`, `CombatFeel.show_fall(actor, from)`, docs/15 ZR-06), 나중에 본 클라이언트에게는 처음부터 누워 있다. 넘어지는 중에 안의 것이 바뀌어 다시 만든 시체도 앞의 시체를 이어받는다. 서 있던 사람은 `die` 동작이 있는 모델이면 그것으로 넘어지고, 엎드려 있었거나 동작이 없는 모델(`style_a`)이면 누운 자세로 섞인다. NPC도 무엇에 죽었든 같은 방법으로 넘어진다(`NpcVisuals.start_fall`). 좀비가 생기면 그 시체의 행이 사라지는 메시지(`BodyVisuals.player_body_gone`)에서 `ZombieRiseHold`가 좀비를 그린다. 시체가 그려져 있는 동안 `player_body_rose`로는 풀지 않고, 다음 캐릭터를 시작해 그 이벤트가 오지 않아도 교대가 된다.
- 일어나는 동작: 상태가 `rising`이면 `StyleAActor.play_rise`가 역할 `rise`(`zombie_rise`, 3.1초)를 섞지 않고(blend 0) `ClientZombieState.rise_elapsed_sec` 위치부터 좀비마다 한 번 재생한다. 늦게 본 사람도 같은 순간을 본다. 스냅샷이 되풀이되거나 맞아도(번쩍임만) 다시 시작하거나 끊기지 않고, 끝나거나 실제로 움직이면 보통 동작으로 넘어간다. 달리는 좀비는 다 일어난 뒤 0.4초에 걸쳐 앞으로 기운다(docs/15 ZR-09). 앞 절반에 죽으면 등을 댄 채 도로 눕고(docs/15 ZR-05), 그 뒤에 죽으면 보통 좀비처럼 쓰러진다. 동작이 없는 모델(`style_a` 좀비)은 같은 시간 동안 서 있고 오류는 없다. 자세한 외형의 생존자는 그림 세트와 관계없이 자기 모델을 쓰므로 `style_a`에서도 일어난다. 테스트 `tests/unit/modular_zombie_presentation_test.gd`, `tests/integration/rise_view_test.gd`.
- 시체의 어둡기(zombie-rise-polish, 2026-12-21): `StyleAActor`가 색에 곱하는 값 하나(`_shade`)를 갖고, 넘어지는 동안 시체 어둡기로, 일어나는 동안 일어난 시간에 맞춰 제 색으로 바꾼다(docs/15 ZR-08). 일어나다 죽으면 그때 어둡기에서 이어진다. 13칸 모델은 바뀌는 동안만 자기 재질 사본의 색을 바꾸고, 자세한 외형의 생존자는 곱하기 오버레이를 쓴다. 피격 번쩍임이 켜져 있으면 오버레이는 `_combat_overlays`에 두었다가 번쩍임이 끝날 때 돌려놓는다. 끝나면 좀비는 함께 쓰는 재질로 돌아가고 매 프레임 처리도 꺼진다. 넘어지는 것을 보지 못한 시체는 처음부터 어둡다. `style_a` 좀비 시체는 예전처럼 어두워지지 않는다. 히트스톱 동안에는 동작과 함께 멈춘다. 테스트 `tests/unit/person_fall_presentation_test.gd`.
- 먼 일반 좀비의 자세 갱신(zombie-lod, 2026-12-22): `ClientView._simplify_zombies`가 그리는 프레임마다(아무도 움직이지 않아도) 일반 13칸 좀비의 `StyleAActor.step_distance`를 부른다. 카메라에서 `actor_lod_distance_m`보다 멀면 `AnimationPlayer`를 수동으로 돌려 `zombie_far_pose_frames`(docs/15 ZL-01) 프레임에 한 번, 그동안 흐른 시간을 한꺼번에 재생한다. 동작의 빠르기는 그대로이고 멀어진 순서대로 차례를 나눠 같은 프레임에 몰리지 않는다. `zombie_far_margin_m`(ZL-02)만큼 더 가까워지면 남은 시간을 재생하고 엔진에 돌려준다. 쓰러지기 시작하면 먼저 엔진에 돌려주고, 쓰러지는 동안과 누운 몸은 건드리지 않는다. 히트스톱 시간은 쌓지 않는다. 활성 카메라가 없으면 모두 가까운 것으로 본다. 사람, `style_a` 좀비, 자세한 생존자였던 좀비는 대상이 아니다.
- 먼 일반 좀비의 메시(zombie-lod, 2026-12-22): 같은 뼈대에 `people/person_modular_far.glb`의 성별 메시 하나(`_far_mesh`)를 더 붙이고 `StyleAActor.show_light`가 부품과 이 메시 중 한쪽만 보인다. `ClientView._simplify_zombies`가 프레임마다 고른다(zombie-near24, 2026-12-22): 카메라에서 `zombie_detail_distance_m`(12m, docs/15 ZL-05) 안이면서 서 있는 좀비 중 가까운 `zombie_detail_count`(24마리, ZL-06)만 자세하고, 가벼운 모델이 된 좀비는 `zombie_far_margin_m`(ZL-03)만큼 더 가까워져야 돌아온다. 시체는 수에 넣지 않고 거리만 본다. 메시에는 모든 부품이 들어 있고 UV2.x가 부품 번호(`FarZombieLook.PARTS`), UV2.y가 텍스처 층이다. `assets/shaders/far_zombie.gdshader`가 입지 않은 부품의 정점을 한 점으로 접는다(그림자 포함). 재질 하나를 모두가 함께 쓰고 다른 것은 인스턴스 값 9개다: 부품 비트, 무늬, 색 6개, 번쩍임. 색은 가까운 부품의 현재 재질에서 그대로 옮기므로(`_show_far_colors`) 달리는 좀비의 붉은 기, 시체 어둡기와 그 변화가 두 쪽에서 같다. 번쩍임 오버레이는 접힌 부품까지 그리므로 인스턴스 값으로 준다. 먼 모델, 텍스처, 셰이더 중 하나라도 없으면 가까운 부품을 모든 거리에서 보인다. 테스트 `tests/unit/far_zombie_look_test.gd`, `tests/unit/zombie_display_test.gd`.
- 테스트: `player_zombie_detail_net_test`의 `test_the_body_gets_up_as_its_zombie_for_every_client`(ENet 3인: 서버 표시·저장·이벤트 순서·늦은 입장·JSON 복원·v4·살아 있는 위조 거부·중복 무시·다음 캐릭터·일반 사망)와 화면 검사(이름표 사망 즉시 숨김, 일반 사망은 몸 유지, 좀비가 되면 몸 숨김). 연결을 빼면 두 검사가 실패한다.

### 14.25 수면 조정(P2-T10, docs/00 ADR-016)

사용자 결정(2026-11-15): "수면시간 좀 줄이자 피로도 높으면 작업도 능력치가 떨어지고", "자는 중 사망은 빼고 위험지수일 때 깨도록, 공격받으면 데미지 입지만, 즉사는 아니에". 이 절이 §14.23(수면)과 §14.6(생존 계약)의 해당 부분보다 우선한다. 임시 가정은 docs/15 §14.1 P2-180~P2-186.

구성: `SurvivalSettings`(값 7개), `SurvivalService`(조작 배율, 위험 기상, 눕기 거부, 자는 중 피격 하한), `BuildInfo.PROTOCOL_VERSION` 8, 클라이언트 HUD 문구. **새 RPC도 메시지 형식 변경도 없다.** 바뀐 것은 본인 이벤트 `player_rest_ended`의 `cause`가 가질 수 있는 값과 휴식 결과의 사유 코드뿐인데, 프로토콜 7 클라이언트는 모르는 `cause`의 이벤트를 버리므로 버전을 올렸다(P2-T10~T12 묶음에서 한 번). `network_service.gd`, `survival_net_module.gd`, `client_survival_state.gd`의 코드는 바뀌지 않았다(원인 목록은 `SurvivalService.REST_END_CAUSES`를 함께 쓴다).

#### 데이터(`SurvivalSettings`, `data/tuning/survival_settings.tres`)

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `rest_fatigue_hours_from_max` | 3.2(전에는 8.0) | 쉬어서 피로가 최대에서 0이 되는 **월드 시간(달력 시간)**. 24배속에서 실제 8분 |
| `fatigue_caution_handling_multiplier` | 0.85 | 피로 범주가 주의일 때 조작 배율에 곱하는 값 |
| `fatigue_danger_handling_multiplier` | 0.6 | 피로 범주가 위험일 때. 주의 값보다 클 수 없다 |
| `rest_wake_on_need_danger` | true | 허기 또는 갈증이 위험 범주가 되면 깬다 |
| `rest_wake_health_fraction` | 0.3 | 체력이 최대 체력 × 이 값 **이하**가 되면 깬다. (0, 1) 안의 값만 허용한다: 0은 "누운 채 죽을 수 있음"이라 사용자 결정과 어긋나 설정 검증에서 막는다 |
| `rest_wake_infection_stage` | 5(말기) | 감염이 이 단계에 도달하면 깬다. 0 = 감염으로는 깨지 않는다(그러면 자다가 좀비화할 수 있다) |
| `rest_hit_min_health` | 1.0 | 자는 중에 맞은 한 대가 남기는 최소 체력(체력 단위). (0, 최대 체력] |

#### 작업 능력(조작 배율)

`SurvivalService.handling_multiplier(player_id)` = `clamp(팔·손 상처 배율 × 피로 배율, min_handling_multiplier, 1)`. 죽은 플레이어는 0, 모르는 플레이어는 1이다.

- 피로 배율은 **피로 욕구의 범주만** 본다: 양호 1.0, 주의 0.85, 위험 0.6. 허기·갈증은 조작 배율에 영향을 주지 않는다(이동 속도·스태미나 회복 페널티는 기존대로 세 욕구 중 가장 나쁜 범주를 쓴다).
- 상처 배율(§14.6: `1 − handling_penalty_per_severity × 팔·손 상처 severity 합`)과 **곱**이고, 하한은 기존 `min_handling_multiplier`(0.25) 하나를 함께 쓴다. 이동 배율(상처 × 욕구, 하한 하나)과 같은 방식이다.
- 근접 전투(§14.10)는 이미 이 값을 피해에 곱하므로 전투 코드는 바뀌지 않았다. 피로 위험이면 맨손·파이프 피해가 60%가 된다.
- **이후 제작·건축·수리 등 "작업"을 추가할 때는 속도나 품질에 `handling_multiplier`를 그대로 곱한다.** 작업 종류별 배율이 따로 필요하면 이 값에 곱하는 형태로 추가한다(피로를 다시 읽지 않는다).
- 범주가 바뀌면 기존 `need_category_changed` 이벤트가 본인에게 가고, 클라이언트 HUD가 그 범주로 문구를 만든다. 배율 수치는 복제하지 않는다.

#### 위험할 때 깸

자는 플레이어는 아래 "위험" 중 하나가 생기는 **그 순간** 깬다. `SurvivalService.rest_danger(player_id) -> String`이 지금의 위험을 돌려준다(없으면 `""`, 모르는·죽은 플레이어도 `""`). 여러 개가 겹치면 표의 순서대로 첫 번째다.

| 위험(= `player_rest_ended`의 `cause`) | 조건 |
|---|---|
| `low_health` | 체력 ≤ `max_health × rest_wake_health_fraction`(기본 30) |
| `thirst` | 갈증이 위험 범주(≥ `need_danger_threshold`, 기본 75). `rest_wake_on_need_danger`가 켜져 있을 때 |
| `hunger` | 허기가 위험 범주. 같은 설정 |
| `infection` | 감염 단계 ≥ `rest_wake_infection_stage`(기본 말기). 0이면 해당 없음 |

- 피로는 위험이 아니다: 아무리 피곤해도 잘 수 있다.
- 시간 피해(출혈·굶주림·탈수·감염 체력 감소)는 여전히 자는 동안 적용되고 그 자체로는 깨우지 않는다. 그 피해로 체력이 기준에 닿는 순간 `low_health`로 깬다. 그래서 **자는 상태에서 시간 피해만으로 체력이 0이 되는 경로가 없다**: 깬 뒤에도 피해가 계속되면 깨어 있는 상태에서 죽는다(이벤트 순서 `player_rest_ended(low_health)` → … → `player_died`).
- 굶주림·탈수 피해는 욕구가 최대(100)일 때만 생기고 위험 범주(75)에서 먼저 깨므로, 기본 설정에서는 자는 동안 그 피해가 시작되지도 않는다.
- 구간 적분(§14.6, §14.16, §14.23): 기상 시점이 구간 경계다. `_advance_player`가 쉬는 구간마다 `_rest_wake_offset`으로 "이 구간 안에서 위험이 시작되는 시점"을 구해, 거기까지만 쉬는 변화율로 적분하고 깨운 뒤 나머지를 깨어 있는 변화율로 적분한다. 욕구는 선형이라 해석적으로, 체력은 사망 시점과 같은 이분법(자연 회복 구간이 지난 뒤 자는 플레이어의 체력은 오르지 않는다)으로 구한다. 감염 단계는 기존의 단계 경계에서 판정한다. 큰 틱 하나와 60Hz 틱의 기상 시각·이후 상태가 같다(배율 24, 1틱·3600틱·7틱 비교 테스트, 허용 오차 0.05).
- 적분은 경계에 반올림 오차만큼 못 미쳐 끝날 수 있어서, 깨울 때 그 값을 경계에 맞춘다(갈증·허기는 위험 임계 이상으로, 체력은 기준 이하로). 그래야 깬 직후의 눕기 요청이 "승인됐다가 다음 틱에 다시 깸"이 아니라 거부된다. 욕구 범주가 그 보정으로 바뀌면 `need_category_changed`를 낸다.
- 이벤트: 본인 `player_rest_ended`의 `cause`가 위 넷 중 하나다. 다른 플레이어에게는 기존 공개 이벤트(`cause` 없음)만 간다: "일어났다"는 사실만 안다. `world_time`은 틱 안의 정확한 기상 시각이다.

**감염 말기와 좀비화**: 좀비화(말기 끝의 사망)는 체력과 무관해서 위 체력 기준으로는 막을 수 없다(기본 수치에서 체력 100으로 감염된 채 계속 자면 말기 끝의 체력이 약 31이라 체력 기준에 닿지 않는다). 그래서 **말기에 들어서는 순간 깨우고, 말기에는 누울 수 없게** 했다(기본값). 이러면 기본 설정에서 누운 채 죽는 경로가 하나도 없다. 좀비화 자체는 자는지와 무관하게 그대로 일어난다(깨어 있는 상태에서 죽는다). `rest_wake_infection_stage`를 0으로 두면 자다가 좀비화할 수 있고 그때는 기존대로 `player_rest_ended(died)` → `player_died`다. 제품 결정이라 docs/15 P2-184에 [사용자 확인 필요]로 적었다.

#### 눕기 거부

`start_rest`는 기존 검사(`unknown_player`, `player_dead`, `not_online`, `already_resting`) 다음에 `rest_danger`를 보고, 위험이 있으면 `cannot_rest_<위험>`(`cannot_rest_low_health`, `cannot_rest_thirst`, `cannot_rest_hunger`, `cannot_rest_infection`)으로 거부한다. 깨는 조건과 눕기 거부 조건이 **같은 함수**라서 "누웠다가 다음 틱에 깨는" 진동이 없다(깬 직후 10틱 동안 매번 거부되는 테스트, 실제 ENet에서 3회 연속 거부 테스트). 위험을 없애면(물을 마심, 체력 회복) 다시 누울 수 있다. 위험 직전(예: 갈증 74)에서는 누울 수 있고 곧 깬다: 진동이 아니라 짧은 잠이다.

#### 자는 중 피격

`apply_damage`가 자는 플레이어에게 적용될 때: 체력 = `max(체력 − 피해, min(rest_hit_min_health, 맞기 전 체력))`. 즉 피해는 그대로 들어가되 그 한 대로 체력이 하한(기본 1) 아래로 내려가지 않고, 이미 하한보다 낮았다면 올려 주지도 않는다. 그리고 깬다(`player_rest_ended`, `cause: "damaged"`).

- 이벤트 계약은 그대로다: `player_wounded`의 `damage`는 들어온 피해량, `health_after`는 실제 남은 체력, `died`는 false. 상처는 평소대로 기록되고 감염 노출 판정도 평소대로다.
- 깬 뒤의 공격은 같은 틱의 것이라도 평소 규칙이다(두 번째 호출은 깨어 있는 플레이어에게 적용된다). 좀비 한 마리의 연속 공격(쿨다운 1.5초)에서 첫 대는 살고 둘째 대에 죽는 것을 단위 테스트로 고정했다.
- 기본 수치에서는 이 하한이 실제로 걸리지 않는다: 자는 플레이어의 체력은 30을 넘고(그 이하면 깨어 있다) 좀비의 한 대는 최대 15다. 큰 피해원이 생겼을 때를 위한 규칙이다.
- 하한까지 내려간 뒤에는 출혈이 있으면 곧 죽을 수 있다(체력 1, 물림 출혈이면 24배속에서 수 초~수십 초). "그 한 대로 즉사하지 않는다"까지가 이 규칙이다(docs/15 P2-185).

#### 복제·정보 공개·저장

- 복제 경로는 §14.14·§14.23 그대로다. 본인: `player_rest_ended`(새 원인 포함), `need_category_changed`, 휴식 결과의 `cannot_rest_<위험>`. 다른 플레이어: 공개 `player_rest_ended`(`cause` 없음)와 공개 `player_wounded`(`died: false`)뿐이다. 무엇이 위험했는지(체력·욕구·감염)는 다른 플레이어에게 가지 않는다(ADR-009). 다만 "스스로 일어났다"는 것과 직전의 공개 피격 유무로 "공격이 아닌 다른 이유로 깼다" 정도는 짐작할 수 있다.
- 저장: 변화 없음. 쉬는 상태는 여전히 저장하지 않고 생존 fragment 스키마(v4)도 그대로다. 새 설정값은 설정 Resource에만 있다.

클라이언트 표시(`scripts/presentation/`): `ClientPresentationFormatter.build_rest_lines`가 휴식 줄 아래에 피로 문구(`fatigue_work_text`: "피로로 작업 능력 저하 (주의)" / "피로로 작업 능력 크게 저하 (위험)")를 붙인다. `format_rest_result`가 `cannot_rest_<위험>`을 문장으로 바꾸고, `format_rest_ended`/`format_survival_notice`가 본인 기상 이벤트를 "…잠에서 깼습니다" 문구로 바꾼다(`ClientView`가 생존 미러의 `event_received`에 연결해 사용 결과 자리에 표시). 화면 설명은 docs/11 §2.9.

테스트: `tests/unit/sleep_tuning_test.gd`(기본값이 실제 8분인지와 설정 검증 11종, 피로 범주별 조작 배율·허기와 갈증은 무관·상처와의 곱·하한·사망, 피로에 따른 근접 피해, 갈증·허기 위험 기상과 틱 안의 기상 시각, 설정을 끈 경우, 출혈 중인 플레이어가 기준 체력에서 깨고 누운 채 죽지 않음(큰 틱 하나), 틱 크기 무관, 말기 기상과 기상 단계를 끈 경우의 좀비화, 위험별 눕기 거부와 우선순위, 깬 직후 재눕기 거부(진동 없음), 자는 중 치명적 피격의 생존·이벤트·다음 피격의 사망, 가벼운 피격과 하한보다 낮은 체력, 좀비 연속 공격), `tests/integration/sleep_tuning_net_test.gd`(서버 1 + 클라이언트 2, 실제 ENet: A가 자다가 갈증 위험으로 깨면 A는 원인을 받고 B는 공개 이벤트 둘만 받음(키 목록 고정, 사적 단어 없음), 깬 뒤 3회 연속 눕기 거부와 거부 횟수, B는 누울 수 있음 / 치명적 피해의 좀비가 자는 A를 공격하면 A가 체력 1로 살아서 깨고 양쪽 미러가 일치, 이후 피격으로 사망), `tests/unit/client_presentation_test.gd`(피로 문구, 거부 문장, 기상 문구, 본인 이벤트만 알림). 뜻이 바뀌어 고친 기존 테스트: `tests/unit/rest_test.gd`의 "누운 채 시간 피해로 죽을 수 있다"(→ 죽기 전에 깬다)와 "사망이 휴식을 끝낸다"(치명적 피격 대신 기상 단계를 끈 좀비화로), `tests/integration/rest_net_test.gd`의 휴식 중 사망(첫 피격은 깨우고 둘째가 죽인다).

### 14.26 자세와 은신(P2-T11, docs/00 ADR-017)

사용자 결정(2026-11-15): "엎드리면 은신효과는 있지만, 자는건 없게, 그래도 움직이는것보다는 적게". 플레이어가 엎드릴 수 있고, 좀비의 시각 감지가 플레이어의 자세와 움직임에 따라 달라진다. 순서는 **엎드림 < 누워 잠 < 움직임**(오른쪽일수록 잘 보인다)이고, 자는 것에는 엎드리기 같은 은신 효과가 없다. 임시 가정은 docs/15 §14.2 P2-189~P2-194.

구성: 새 도메인 `scripts/domain/posture/`(`PlayerPosture`, `PostureSettings`, `PostureService` = ServerSystem `posture`), `ServerSystem`·`ServerWorld`의 훅 넷(§14.5), `ZombieService`(시야 거리에 가시성 곱), `ZombieSettings.tracked_target_min_visibility`, `PlayerNoiseService`(발소리 배율), `CombatService`(공격 차단 사유), `SurvivalService.rest_changed` 시그널, 새 NetModule `PostureNet`(`PostureNetModule`, `PostureNetSettings`, `ClientPostureState`), 클라이언트 엎드리기 키·HUD·엎드린 캡슐. `network_service.gd`는 수정하지 않았다. `PROTOCOL_VERSION`은 P2-T10에서 올린 8 그대로다(묶음에서 한 번).

#### 결합 방식

좀비·발소리·전투는 자세를 모른다. 각자 `ServerWorld`에 "이 플레이어의 가시성 / 발소리 배율 / 공격 차단 사유"를 묻고, `ServerWorld`가 모든 시스템의 훅 값을 모은다. 자세 시스템은 그 훅에 답할 뿐이다. 자세 시스템이 아는 다른 시스템은 생존 하나이고(`is_resting`, `start_rest`, `stop_rest`, `is_alive`: 공개 API만), 생존은 자세 시스템을 모른다: 휴식의 시작·끝과 사망을 시그널로 알릴 뿐이고 연결은 `ServerComposition`이 한다(§14.20과 같은 방식). 등록 순서는 `survival` → `posture` → `noise` → `player_noise` → `zombie` → `combat`이라 발소리와 좀비가 같은 틱의 자세·이동을 본다.

#### 자세 모델

`PlayerPosture.Kind`: `STANDING`(서 있음), `PRONE`(엎드림), `RESTING`(누워 잠). 네트워크·이벤트 이름은 `standing`, `prone`, `resting`. 한 플레이어는 항상 셋 중 하나다.

- "누워 잠"은 §14.23의 휴식 그 자체다(`SurvivalService`가 소유). 자세 시스템은 "엎드림"만 소유하고 셋을 하나의 자세로 보고한다: `posture_of` = 쉬는 중이면 `RESTING`, 아니고 엎드림 표시가 있으면 `PRONE`, 아니면 `STANDING`.
- 엎드린 채 누우면(어느 의도로든) 엎드림이 끝난다. 잠에서 깨면(일어나기, 피격, 위험 기상) 서 있는 자세다. 엎드린 자세로 되돌아가지 않는다.
- 죽으면 엎드림이 끝난다(죽은 캐릭터에게는 자세가 없다: `STANDING`으로 보고). 퇴장하면 조용히 끝나고 재접속하면 서 있다. 새 캐릭터는 서서 시작한다.
- 자세 전환에는 시간이 걸리지 않는다(요청이 승인되는 틱에 바뀐다, docs/15 P2-190).

#### 데이터(`PostureSettings`, `data/tuning/posture_settings.tres`)

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `standing_moving_visibility` | 1.0 | 서서 움직이는 플레이어의 가시성(기준) |
| `standing_still_visibility` | 0.9 | 서서 가만히 있는 플레이어 |
| `resting_visibility` | 0.8 | 누워 자는 플레이어 |
| `prone_moving_visibility` | 0.6 | 엎드려 기는 플레이어 |
| `prone_still_visibility` | 0.4 | 엎드려 가만히 있는 플레이어 |
| `moving_min_speed_mps` | 0.5 | 한 틱에 서버가 이만큼 이상의 속도로 움직였으면 "움직이는 중" |
| `moving_memory_sec` | 0.5 | 마지막으로 움직인 틱 뒤 이 시간(실제 초) 동안은 계속 "움직이는 중" |
| `prone_movement_multiplier` | 0.35 | 엎드린 플레이어의 이동 속도 배율(4m/s → 1.4m/s) |
| `prone_footstep_loudness_multiplier` | 0.4 | 엎드린 플레이어의 발소리 세기 배율 |
| `prone_footstep_stride_multiplier` | 0.5 | 엎드린 플레이어의 보폭 배율(2m → 1m마다 발소리) |
| `prone_blocks_attack` | true | 엎드린 채 근접 공격 불가 |
| `max_pending_events` | 256 | 네트워크 계층이 가져가기 전까지 보관하는 이벤트 수 |

검증(`validate()`): 가시성은 모두 0~1이고, 사용자가 정한 순서를 설정 오류로 막는다: 엎드려 정지 ≤ 엎드려 이동 < 누워 잠 < 서서 움직임, 서서 정지 ≤ 서서 움직임. 그래서 "자는 것이 엎드린 것보다 잘 숨는" 설정이나 "자는 것이 움직이는 것만큼 잘 보이는" 설정은 서버가 시작하지 않는다.

#### 서버 규칙(`PostureService`)

| API | 계약 |
|---|---|
| `posture_of(player_id) -> PlayerPosture.Kind` | 현재 자세. 모르는·오프라인·죽은 플레이어는 `STANDING` |
| `is_prone(player_id) -> bool` | 엎드려 있는지 |
| `is_moving(player_id) -> bool` | 서버가 최근에 움직였는지(아래 "움직이는 중") |
| `visibility_multiplier(player_id) -> float` | `PostureSettings.visibility(자세, 움직이는 중)`. 이 시스템이 아직 추적하지 않는 플레이어(월드에 없거나 접속 뒤 첫 틱 전)는 1.0 |
| `request_posture(world, player_id, wanted) -> ActionResult` | 원하는 자세로 바꾼다. 성공 이벤트는 아래 `player_posture_changed`. 실패 사유(순서대로): `posture_unavailable`(월드나 생존 시스템 없음), `bad_posture`(자세 값이 아님), `not_online`(오프라인, 캐릭터 없는 접속자, 모르는 플레이어), `unknown_player`(생존 상태 없음), `player_dead`, `already_in_posture`, 또는 `SurvivalService.start_rest`/`stop_rest`의 사유(`already_resting`, `cannot_rest_<위험>` 등). 실패하면 아무것도 바뀌지 않는다 |
| `drain_events() -> Array[Dictionary]` | 네트워크용 읽기 전용. 지난 호출 이후의 이벤트 |

`request_posture`의 전환: `resting` 요청은 `start_rest`(§14.23·§14.25의 규칙과 거부 사유 그대로), 누워 자는 중의 `standing` 요청은 `stop_rest`, 엎드린 중의 `standing` 요청은 엎드림 해제, `prone` 요청은 서 있으면 바로 엎드리고 자는 중이면 깨운 뒤 엎드린다(이벤트 둘: `standing`, `prone`).

이벤트(JSON-safe, 변화마다 하나): `{event_type: "player_posture_changed", player_id, posture: "standing"|"prone"|"resting", previous: 같은 이름들, world_time}`. 휴식의 시작·끝도(어느 경로로 일어났든 `rest_changed` 시그널을 받아) 이 이벤트로 기록된다. 퇴장과 새 캐릭터 시작은 이벤트가 없다.

**엎드림의 효과**(모두 훅을 통해서다):

- 이동: `player_movement_multiplier`가 0.35를 돌려준다. `ServerWorld`가 다른 시스템의 배율(상처·욕구)과 곱한다. 클라이언트가 보내는 것은 기존 이동 의도 그대로이고 속도는 서버가 정한다.
- 공격: `player_attack_block_reason`이 `player_prone`을 돌려준다(`prone_blocks_attack`). 근접 공격이 거부되고 스태미나·쿨다운·소음·이벤트가 없다(§14.10). **아이템은 다룰 수 있다**: 줍기·내려놓기·먹기·붕대·치료제는 엎드린 채로 된다(`player_action_block_reason`에는 답하지 않는다). 어떤 행동도 자세를 바꾸지 않는다.
- 발소리: 세기 ×0.4, 보폭 ×0.5(§14.11). 청각 규칙 자체는 그대로다.
- 피격·시간 피해는 자세와 무관하고 자세를 바꾸지 않는다.

**움직이는 중**: 자세 시스템이 매 틱(`step`: 같은 틱의 `step_movement` 뒤) 접속 중인 플레이어의 이전 서버 위치와 지금 서버 위치를 비교한다. XZ 이동 속도가 `moving_min_speed_mps` 이상이면 그 행동 시각을 기록하고, 그 뒤 `moving_memory_sec` 동안 "움직이는 중"이다(좀비는 0.5초마다 판단하고 플레이어는 매 틱 움직이므로, 잠깐 멈춘 것은 숨은 것이 아니다). 근거는 서버 위치뿐이다: 이동 의도가 왔어도 위치가 바뀌지 않았으면(자는 플레이어) 움직임이 아니고, 클라이언트가 자기 움직임에 대해 보내는 값은 없다. 리스폰처럼 위치가 건너뛰는 경우도 한 번의 움직임으로 센다(새 캐릭터 시작은 추적을 새로 시작해 예외).

#### 좀비 시야(§14.9에 추가)

좀비가 플레이어를 처음 볼 수 있는 거리 = `sight_range_m × light_sight_multiplier × 가시성`. 기본 수치(시야 25m)에서: 서서 움직임 25m, 서서 정지 20m, 누워 잠 15m, 엎드려 이동 10m, 엎드려 정지 5m. 시야각(좌우 60도)은 그대로다. 가시성 0이면 바로 앞에서도 보이지 않는다(기본값에는 0이 없다).

**이미 추격 중인 좀비**: 추격·공격 중이고 직전 판단에서 보였던 그 대상에게는 가시성의 하한 `ZombieSettings.tracked_target_min_visibility`(기본 1.0)가 적용된다. 이 값은 대상이 지금도 시야 판정을 통과하는지에만 영향을 준다. ADR-028 뒤에는 시야 판정을 통과하지 못해도 `pursuit_break_distance_m`(기본 30m) 안이면 현재 서버 위치를 계속 추격하므로, 엎드리기·시야 거리·시야각·벽/닫힌 문 가림으로 추격을 끊을 수 없다. 30m를 넘으면 마지막 추적 위치를 수색한다. 다른 좀비(그 플레이어를 아직 발견하지 않은 좀비)에게는 항상 일반 가시성과 가림을 적용한다. 확정값은 docs/15 P2-192에 기록한다.

청각: 규칙을 바꾸지 않았다. 엎드린 플레이어의 발소리가 작을 뿐이다. 근접 공격 소음, 다른 소음원은 자세와 무관하다.

#### 네트워크 메시지(`PostureNetModule`, 노드 이름 `PostureNet`)

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_posture(request_id: int, posture: String)` | 0 reliable | 아래 "요청 검증" |
| S→요청자 | `_rpc_posture_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |
| S→모든 접속자 | `_rpc_posture_rows(rows: Array)` | 0 reliable | 서버 발신만 수용, 배열, 행마다 `{player_id: String, posture: String}`의 키가 정확히 둘이고 자세 이름이 셋 중 하나. 틀린 행만 버린다. 최대 256행 |

의도 설계: 토글이 아니라 **원하는 자세**(`standing`, `prone`, `resting`)를 보낸다(§14.23의 휴식 의도와 같은 이유: 미러가 한 박자 늦어도 반대 동작이 되지 않고 거부될 뿐이다). 대상 플레이어 인자가 없다(행위자는 보낸 peer의 플레이어). 위치·속도·"숨었다" 같은 인자도 없다: 엎드렸는지, 얼마나 느린지, 얼마나 보이는지는 모두 서버가 정한다. 인자를 더 붙인 호출은 엔진이 거부한다(테스트로 고정).

**기존 휴식 RPC와의 관계**: `SurvivalNet`의 `_rpc_request_rest(request_id, lie_down)`(§14.23)는 그대로 둔다. 새 의도의 `resting`/`standing`(자는 중)은 같은 서버 규칙(`start_rest`/`stop_rest`)으로 가는 다른 입구이고, 어느 쪽으로 눕든 자세 모델은 일관된다(엎드림 해제, 자세 행 복제, 생존 미러의 `resting`). 기존 클라이언트 API(`SurvivalNetModule.request_rest`)와 그 테스트를 깨지 않으려고 하나로 합쳐 지우지 않았다. 기본 클라이언트는 휴식 키에 기존 휴식 의도를, 엎드리기 키에 새 의도를 쓴다. 휴식 RPC를 없애고 자세 의도로 통합할지는 docs/15 P2-193.

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 바뀌지 않고 `rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`가 int가 아니거나 `posture`가 String이 아님 | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_posture` | 자세 이름이 셋 중 하나가 아님(대소문자 구분, 16자 초과 포함) | 보냄 |
| 5 | `rate_limited` | peer별 토큰 버킷(`PostureNetSettings.posture_intent_rate_per_sec`/`posture_intent_burst`, 기본 4/s·버스트 4) | 보냄 |
| 6 | `posture_unavailable` | 월드에 자세 시스템이 없음(조립 오류) | 보냄 |
| 7 | `PostureService`의 사유(`not_online`, `player_dead`, `already_in_posture`, `already_resting`, `cannot_rest_<위험>` 등) | 규칙이 거부. 횟수만 센다 | 보냄 |

승인되면 서버는 그 자리에서 자세 행을 모든 접속자에게 보낸 뒤 결과를 보낸다(같은 채널이라 요청자는 자기 자세 변화를 결과보다 먼저 받는다). 요청 없이 일어난 변화(피격으로 깸, 사망, 휴식 RPC)는 다음 서버 틱에 보낸다.

접속 조각(`snapshot.modules.PostureNet`): `{schema_version: 1, players: [{player_id, posture}, ...]}`(월드에 있는 전 플레이어). 캐릭터 없는 접속자도 받는다(자신의 행은 없다). 행이 없는 플레이어는 서 있는 것으로 본다.

복제와 정보 공개(ADR-009): 자세는 옆에서 보면 보이는 사실이라 **모든 접속자에게** 보낸다(누워 있음과 같은 부류, §14.23). 행에는 플레이어와 자세뿐이다. 보내지 않는 것: 왜 바뀌었는지, 이전 자세, 가시성 수치, 움직이는 중인지, 어느 좀비가 그 플레이어를 보는지. 거리·시야 제한은 없다(다른 공개 사실과 같다).

`ClientPostureState`: `posture_of(player_id) -> PlayerPosture.Kind`(본인과 다른 플레이어 모두, 모르면 `STANDING`), `is_prone`, 시그널 `posture_changed(player_id, posture)`·`changed`. 접속 조각이 틀리면 통째로 버리고(전원 서 있음), 퇴장한 플레이어의 행은 지운다.

클라이언트 표면(`PostureNetModule`): `request_posture(posture: PlayerPosture.Kind) -> int`(요청 번호, join 전이면 `NO_REQUEST`), `signal posture_result(request_id, ok, reason)`, `send_raw_posture_request(request_id, posture)`(테스트 전용).

#### 저장

자세는 **저장하지 않는다**(쉬는 상태와 같은 세션 상태, §14.23). `to_world_document()`·`to_player_fragment()` 모두 빈 문서이고 저장 스키마는 바뀌지 않았다. 퇴장하면 해제되고 재시작 뒤에는 접속자가 없어 엎드린 사람이 있을 수 없다. 자세 변경만으로는 저장이 일어나지 않는다.

클라이언트 표시(`scripts/presentation/`): 엎드리기 키(`ClientPresentationSettings.prone_key`, 기본 C)를 누르면 본인이 엎드려 있으면 `standing`, 아니면 `prone`을 요청한다(자는 중이면 서버가 깨운 뒤 엎드린다). 요청 간격은 휴식 키의 값을 함께 쓴다. 생존 HUD 끝에 자세 줄: "자세: 서 있음 | 엎드리기 [C]", "자세: 엎드림 (은신 중) | 일어서기 [C]", "자세: 누워 잠 | 엎드리기 [C]". 엎드린 캡슐은 앞으로 기울여(`prone_tilt_rad`, 기본 1.25rad) 바닥에 붙인다: 뒤로 완전히 누운 자는 캡슐(`rest_tilt_rad` = π/2)이나 어두운 색의 죽은 캡슐과 구분된다. 엎드린 채 공격하면 "엎드린 채로는 공격할 수 없습니다"를 표시한다. 화면 설명은 docs/11 §2.10.

테스트: `tests/unit/posture_test.gd`(기본값과 설정 검증 10종·자세 이름·가시성 표, 조립 순서와 저장 없음, 엎드리기·일어서기의 이벤트와 거부 사유, 캐릭터 없는 접속자, 엎드림과 수면이 하나의 자세 모델(양쪽 경로, 깨면 서 있음, 자는 중 → 엎드림, 위험 시 거부), 사망·퇴장·새 캐릭터, 엎드려 이동 속도와 상처 배율과의 곱, 엎드린 채 공격 거부와 줍기·먹기·내려놓기 허용, 발소리 수·세기·들리는 거리, 움직이는 중 판정과 기억 시간·이동 의도만으로는 움직임이 아님, 같은 거리에서 서 있으면 보이고 엎드리면 안 보임, 자세별 시야 거리 경계(±0.5m)와 "자는 플레이어는 움직이는 플레이어보다 덜 보이고 엎드린 플레이어보다 잘 보임", 추격 중 엎드리면 가시성 하한 1.0에서는 계속 보이고 하한 0에서는 보이지 않지만 30m 안 추격은 양쪽 모두 유지, 30m 밖에서 놓친 뒤 엎드리면 재발견되지 않고 일어서면 발견됨, 월드 훅의 곱·제한·잘못된 값 무시·공격 차단 순서), `tests/integration/posture_net_test.gd`(서버 1 + 클라이언트 2~3, 실제 ENet: A가 엎드리면 서버·A·B·늦게 온 C의 미러 일치, 같은 이동 의도에서 A의 이동 거리가 B의 약 0.35배, 일어서기, B가 받은 변화 2개와 생존 이벤트 0개, 엎드린 채 퇴장·재접속 / 같은 거리의 서 있는 B는 좀비가 보고 엎드린 A는 못 봄, 양쪽 좀비 미러의 추격 / 휴식 RPC와 자세 의도를 섞어 쓴 흐름, 엎드린 채 공격 거부, 사망 / 조작된 요청 11종과 인자를 더 붙인 호출·잘못된 상태·남의 자세를 바꾸려는 요청·클라이언트가 보낸 서버 메시지 / join 전 요청과 캐릭터 없는 접속자 / 빈도 초과 / 설정·RPC 구성·요청 검증 규칙 / 미러의 페이로드 검증), `tests/unit/client_presentation_test.gd`(엎드리기 키 등록·검증, 자세 HUD 줄, 결과 문구, 엎드린 캡슐의 기울기와 높이). 고친 기존 테스트: `tests/unit/server_system_seam_test.gd`의 시스템 등록 순서 목록에 `posture` 추가.

### 14.27 다른 플레이어 치료(P2-T12, docs/00 ADR-018)

사용자 결정(2026-11-15): "남 치료도 가능하게". 붕대와 치료제를 가까이 있는 다른 플레이어에게 쓸 수 있다. 클라이언트는 아이템과 대상 플레이어만 지정하고, 거리·대상 상태·효과는 서버가 판정한다. 이 절이 §14.21·§14.22의 "대상은 항상 아이템을 쓰는 플레이어 자신이다"보다 우선한다(자기 사용 경로는 그대로다). 임시 가정은 docs/15 §14.3 P2-195~P2-199.

구성: `ItemConsumption.try_use_on`(서버 규칙, `try_consume`과 효과 적용부를 함께 쓴다), `ItemDefinition.is_treatment()`, `GameplaySettings.treat_range_m`·`allow_feeding_others`, `InventoryNetModule`(새 의도 RPC와 결과, 치료 알림), 클라이언트 `TreatTargetPolicy`(대상 후보 선택)·남에게 쓰기 키 조합·HUD. `network_service.gd`, `survival_service.gd`, `survival_net_module.gd`는 수정하지 않았다. `PROTOCOL_VERSION`은 P2-T10에서 올린 8 그대로다(묶음에서 한 번).

#### 데이터

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `GameplaySettings.treat_range_m` | 2.5 | 치료하는 플레이어와 대상 사이의 최대 거리(m). 서버가 가진 두 위치 사이의 거리이고 줍기 사거리와 같은 방식(3차원 거리, 경계 포함)이다 |
| `GameplaySettings.allow_feeding_others` | true (P2-T13, ADR-019. P2-T12에서는 false) | 켜면 음식·물도 남에게 줄 수 있다(대상의 허기·갈증이 준다). 끄면 치료 효과(붕대·치료제)만 남에게 쓸 수 있다 |

`ItemDefinition.is_treatment()`: 지혈 효과나 치료 효과가 있는 아이템(붕대, 치료제). `allow_feeding_others`가 꺼져 있을 때 남에게 쓸 수 있는 종류의 기준이다. 아이템 정의 데이터는 바뀌지 않았다.

**음식·물을 남에게 주기(P2-T13, docs/00 ADR-019).** 사용자 결정(2026-11-15): "음식 물은 아이템 형식이라 남에게 줄 수 있게". 기본값을 켰을 뿐 서버 규칙·RPC·알림 형식은 P2-T12 그대로다(`PROTOCOL_VERSION` 8 유지). 주는 쪽의 한 단위가 줄고(`remove_player_item`) 받는 쪽의 허기·갈증이 `reduce_needs(target)`로 내려간다: 아이템이 받는 쪽 인벤토리로 옮겨 가지는 않는다(옮겨 가는 "건네기"는 P2-T14, §14.28). 검사 순서는 아래 표와 같고, 음식·물에는 대상 상태에 따른 거부(표의 12)가 없다: 자기가 먹을 때처럼 받는 쪽의 허기·갈증이 0이어도 수락되고 소비된다(§14.18, ADR-013). 그래서 음식·물로는 대상에 대해 알아낼 수 있는 것이 없다. 알림은 치료와 같다: 받는 쪽은 `{scope: "target", user_id, definition_id, ok: true, ...}`, 다른 접속자는 `{scope: "public", user_id, target_id, world_time}`(무엇을 줬는지 없음). 받는 쪽의 욕구 변화는 본인의 기존 생존 스냅샷으로만 간다. 테스트: `treat_other_test.gd::test_by_default_food_is_given_to_another_player_close_by`, `treat_other_net_test.gd::test_a_client_gives_food_and_water_to_another_player`.

#### 서버 규칙(`ItemConsumption.try_use_on(world, user_id, item_instance_id, target_id) -> ActionResult`)

`target_id`가 빈 문자열이거나 사용자 자신의 ID면 **자기 사용**이다: `try_consume`을 그대로 부르고 이벤트(`item_consumed`)와 사유도 그것이다. 그 밖에는 아래 순서로 검사하고, 하나라도 걸리면 아무것도 바뀌지 않는다(아이템·두 플레이어의 생존 상태·이벤트·트랜잭션 모두).

| 순서 | 사유 코드 | 조건 |
|---|---|---|
| 1 | `not_online` | 사용자가 월드에 없음(오프라인, 캐릭터 없는 접속자, 모르는 플레이어) |
| 2 | `consumption_unavailable` | 생존 시스템 없음(조립 오류) |
| 3 | `unknown_player` / `player_dead` | 사용자의 생존 상태가 없음 / 사용자가 죽음 |
| 4 | `player_resting` 등 | 사용자가 행동할 수 없음(`player_action_block_reason`: 자는 플레이어는 먼저 일어나야 한다). 엎드린 사용자는 쓸 수 있다 |
| 5 | `unknown_item` / `item_not_in_inventory` | 그 아이템이 없음 / 사용자가 들고 있지 않음(남의 것, 월드의 것). 네트워크 계층은 둘을 `item_not_in_inventory` 하나로 알린다 |
| 6 | `not_consumable` | 사용 효과가 없는 아이템 |
| 7 | `not_usable_on_others` | 남에게 줄 수 있는 효과가 없음(`allow_feeding_others`를 끈 서버의 음식·물. 기본 설정에서는 사용 효과가 있는 아이템이면 모두 통과한다) |
| 8 | `target_unavailable` | 대상이 월드에 없음: 모르는 ID, 오프라인, 캐릭터 없는 접속자. **셋을 한 사유로 합쳤다**(플레이어 ID가 존재하는지 떠볼 수 없게) |
| 9 | `target_dead` | 대상이 죽음 |
| 10 | `target_too_far` | 서버 위치 기준 거리 > `treat_range_m` |
| 11 | `bad_need_amount` | (음식을 남에게 주는 설정에서) 정의의 수치가 잘못됨 |
| 12 | `not_bleeding`, `not_infected` / `too_late` | 대상에게 치료할 것이 없음(§14.21·§14.22의 규칙을 대상에게 적용). 지혈·치료 효과가 모두 있는 아이템은 적용되는 것만 적용하고, 둘 다 적용되지 않으면 지혈 쪽 사유가 먼저다 |

순서의 뜻: 사용자가 쓸 수 있는 아이템을 들고 있기 전에는 대상에 대해 아무것도 보지 않는다(5~7이 8보다 앞). 대상의 상태(12)는 가장 마지막, 곧 대상 바로 옆에서 치료를 시도한 경우에만 본다(10이 12보다 앞): 멀리 있는 플레이어에게 치료제를 "써 봐서" 감염 여부를 알아낼 수 없다. 죽음(9)과 거리(10)는 이미 공개된 사실이다.

- **원자성**: 모든 조건을 먼저 검사한 뒤 사용자의 인벤토리에서 한 단위를 빼고(`remove_player_item`, 트랜잭션 하나) 대상에게 효과를 적용한다. 거부되면 아이템은 그대로 남는다(치료품은 낭비되지 않는다, §14.21과 같다).
- **효과는 대상의 것, 아이템은 사용자의 것**: 붕대는 대상의 가장 심한 출혈 상처부터 지혈하고(`stop_worst_bleeding(target)`), 치료제는 대상의 감염을 해제한다(`apply_infection_treatment(target)`, 치료 가능 단계는 §14.22 그대로). 사용자 자신의 상처·감염은 건드리지 않는다. 남에게 쓸 때 먹기·마시기 효과는 `allow_feeding_others`가 켜져 있을 때만(기본 켬, P2-T13) 적용되고, 그때는 대상의 허기·갈증이 내려간다.
- **대상의 동의는 없다**: 대상은 거부할 수 없다. 남에게 줄 수 있는 효과가 모두 이로운 것(지혈, 감염 해제, 설정 시 식사)뿐이라는 전제다(PvP 비활성, docs/00). 대상에게서 빼앗는 것은 없다(docs/15 P2-197).
- **자는·엎드린 대상**: 치료할 수 있고, 치료받아도 깨지 않는다(자는 동료에게 붕대를 감아 줄 수 있다). 자세도 바뀌지 않는다.
- **죽은 대상, 오프라인 대상, 캐릭터 없는 접속자**: 대상이 될 수 없다(`target_dead`, `target_unavailable`). 캐릭터 없는 접속자는 사용자도 될 수 없다(`not_online`).
- 성공 이벤트 `{event_type: "item_used_on_player", player_id(사용자), target_id, item_instance_id, definition_id, remaining_quantity, hunger_reduced, thirst_reduced, bleeding_stopped_wound_ids, infection_cured_from, world_time}`. 서버 로그와 반환값으로만 쓰이고 그대로 복제되지 않는다.
- `ItemConsumption.is_target_state_refusal(reason)`: 사유가 대상의 상태(12)에 관한 것인지. 네트워크 계층이 "치료를 시도했다"는 알림을 보낼지 정하는 데 쓴다.

#### 네트워크 메시지(`InventoryNetModule`에 추가, §14.17·§14.18)

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_use_on(request_id: int, item_instance_id: String, target_player_id: String)` | 0 reliable | 아래 "요청 검증" |
| S→요청자 | `_rpc_use_on_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |
| S→대상·제3자 | `_rpc_treatment_notice(notice: Dictionary)` | 0 reliable | 서버 발신만 수용, `InventoryNetModule.is_valid_treatment_notice`: scope별 정확한 키, 서로 다른 두 플레이어 ID, 받는 쪽이 맞는지(대상 알림은 대상만, 공개 알림은 사용자도 대상도 아닌 쪽만) |

기존 소비 의도(`_rpc_request_consume(request_id, item_instance_id)`)는 **그대로다**: 인자가 둘이고 항상 자기 자신에게 쓴다. 새 의도는 대상 인자가 하나 더 있는 별도 RPC이고, 대상이 비어 있으면 소비 의도와 같은 결과를 낸다(자기 사용 경로와의 호환). 그래서 §14.21·§14.22의 "소비 의도로는 남을 치료할 수 없다"는 테스트는 그대로 통과한다. 위치·거리·효과·대상의 상태를 싣는 인자는 없고, 인자를 더 붙인 호출은 엔진이 거부한다(테스트로 고정).

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 바뀌지 않고 `rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`가 int가 아님, 아이템 ID나 대상 ID가 String이 아님 | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_item_id` | 아이템 ID가 비었거나 64자 초과 | 보냄 |
| 5 | `bad_target_id` | 대상 ID가 64자 초과(빈 문자열은 "자기 자신"이라 허용) | 보냄 |
| 6 | `rate_limited` | peer별 토큰 버킷. **소비 의도와 같은 버킷**(`consume_intent_rate_per_sec`/`consume_intent_burst`)을 쓴다: 남에게 쓰는 것도 사용이다 | 보냄 |
| 7 | 서버 규칙의 사유(위 표) | `unknown_item`은 `item_not_in_inventory`로 바꿔 알린다 | 보냄 |

**결과와 정보 공개**(ADR-009, ADR-018). 누가 무엇을 받는가:

| 받는 쪽 | 받는 것 | 그것으로 알게 되는 것 |
|---|---|---|
| 사용자(요청자) | 결과 `(ok, reason)`와 자기 인벤토리 변화(줄어든 묶음) | 아래 표. 그 밖의 것은 받지 않는다: 대상의 체력, 상처 목록·부위, 지혈된 상처 ID, 남은 출혈 수, 감염 단계 이름, 대상의 생존 이벤트 |
| 대상 | 자기 생존 이벤트·스냅샷(§14.14: `player_bleeding_stopped`, `player_infection_cured`)과 대상 알림 `{scope: "target", user_id, target_id, definition_id, ok, reason, world_time}` | 누가 무엇을 자기에게 썼고 효과가 있었는지. 효과가 없었던 시도(`ok: false`)도 받는다(예: 치료제를 놓으려 했다) |
| 제3자(다른 접속자 전부) | 공개 알림 `{scope: "public", user_id, target_id, world_time}` | "A가 B를 돌봤다"는 사실뿐. 어떤 아이템인지, 성공했는지, B의 상처·감염은 받지 않는다 |

사용자가 결과 사유로 알게 되는 것(사용자가 감수하기로 한 범위):

| 아이템 | 결과 | 드러나는 것 |
|---|---|---|
| 붕대 | 승인 | 대상에게 출혈 중인 상처가 있었다(적어도 한 곳이 지혈됐다). 몇 곳이 더 출혈 중인지는 모른다 |
| 붕대 | `not_bleeding` | 대상에게 출혈 중인 상처가 없다 |
| 치료제 | 승인 | 대상이 감염돼 있었고 치료 가능한 단계(잠복·초기)였다. 지금은 감염이 없다 |
| 치료제 | `not_infected` | 대상이 감염되지 않았다 |
| 치료제 | `too_late` | 대상이 감염돼 있고 치료 가능 단계를 지났다(진행·중증·말기 중 어느 것인지는 모른다) |
| 모든 아이템 | `target_dead`, `target_too_far`, `target_unavailable` | 이미 공개된 사실(생사, 위치, 접속)뿐 |

공개 알림은 **성공한 사용과, 대상의 상태 때문에 거부된 시도(`not_bleeding`, `not_infected`, `too_late`) 모두에** 보낸다. 제3자에게는 둘이 똑같이 보이므로, 옆에서 본 사람은 "치료가 필요했는지"를 알 수 없다(치료제 사용의 성공만 알리면 대상의 감염이 제3자에게 드러난다). 그보다 앞에서 거부된 요청(남의 아이템, 음식, 없는 대상, 죽은 대상, 먼 대상)과 자기 사용은 아무에게도 알리지 않는다. 대상과 제3자에게 보내는 알림에 거리·시야 제한은 없다(다른 공개 사실과 같다).

저장: 먹기·붕대·치료제와 같다(§14.18). 남에게 쓴 것만으로는 저장하지 않고 다음 저장에 들어가며, `save_after_consume`을 켜면 결과 전송 전에 저장한다. 저장 스키마는 바뀌지 않았다.

클라이언트 표면(`InventoryNetModule`): `request_use_on(item_instance_id, target_player_id) -> int`(요청 번호, join 전이면 `NO_REQUEST`), `signal use_on_result(request_id, ok, reason)`, `signal treatment_seen(notice)`, `recent_treatment_notices()`(최근 16개), `send_raw_use_on_request(...)`(테스트 전용).

클라이언트 표시(`scripts/presentation/`): `TreatTargetPolicy.pick_target(local_player_id, players, excluded_ids, facing_yaw, range_m, half_angle_rad)`가 미러의 위치에서 "카메라가 바라보는 방향의 가장 가까운 다른 플레이어"를 고른다(XZ 평면, 사거리 `treat_target_range_m` 2.5m, 반각 `treat_target_half_angle_deg` 60도, 죽은 플레이어 제외, 거리가 같으면 ID가 작은 쪽). 순수 함수이고 고른 ID를 보낼 뿐이다: 실제로 치료할 수 있는지는 서버가 정한다. 남에게 쓰기는 **보조 키(`treat_other_modifier_key`, 기본 Shift)를 누른 채 붕대 키(B)나 치료제 키(V)**다. 보조 키 없이 누르면 지금까지처럼 자기에게 쓴다. P2-T13부터 음식 키(F)·물 키(G)도 보조 키와 함께 누르면 남에게 준다(`ConsumeIntentPolicy.is_usable_on_others`가 네 종류 모두 true). 생존 HUD 끝에 "줄 대상: 이름 | 음식 [Shift+F] 물 [Shift+G] 붕대 [Shift+B] 치료제 [Shift+V]" 또는 "줄 대상: 없음 (가까이서 바라보기)"가 붙는다(매 물리 프레임 후보를 다시 고르고 바뀌면 HUD를 갱신한다). 결과는 사용 결과 자리에 문장으로 표시하고("남에게 사용 승인", "남에게 사용 거부: 상대에게 출혈이 없습니다" 등), 대상·제3자가 받는 알림은 이벤트 로그에 한 줄로 남긴다("영희이(가) 나에게 붕대 사용", "영희 → 민수 돌봄"). 화면 설명은 docs/11 §2.11.

테스트: `tests/unit/treat_other_test.gd`(설정·아이템 종류·대상 상태 사유 분류, 붕대로 남의 가장 심한 출혈을 지혈하고 자기 상처는 그대로임·이벤트·한 트랜잭션, 치료제의 성공·`not_infected`·`too_late`, 지혈+치료 아이템, 대상 검증(없는 ID, 좀비 ID, 오프라인, 사망), 캐릭터 없는 접속자는 대상도 사용자도 아님, 사거리 경계(정확히 사거리는 승인, 0.01m 밖은 거부)와 설정, 자는·엎드린 대상과 깨우지 않음·엎드린 사용자·자는 사용자, 사용자와 아이템 검증(남의 것, 월드의 것, 없는 ID, 플레이어 ID, 효과 없는 아이템, 오프라인·사망 사용자), 음식 불가와 설정 시 허용, 자기 사용과의 호환, 검사 순서, 거부마다 인벤토리 스냅샷·두 사람의 생존 fragment 불변과 트랜잭션·이벤트 0개), `tests/integration/treat_other_net_test.gd`(서버 1 + 클라이언트 3, 실제 ENet: A가 B에게 붕대 → 서버와 B 미러의 출혈 상태 일치, A 인벤토리 감소, A는 결과만(알림·생존 이벤트 0개), B는 대상 알림과 본인 지혈 이벤트, C는 공개 알림만(키 목록 고정, 사적 단어 없음, 생존 이벤트 0개) / 출혈이 없을 때의 거부와 보존, 그때도 B·C가 같은 알림을 받음 / 비감염 B에게 치료제 → `not_infected`·보존, 감염된 B → 완치, 너무 늦은 단계 → `too_late`, C의 미러 불변 / 자기 사용 / 남의 아이템·없는 아이템·음식·없는 대상·먼 대상·죽은 대상·오프라인 대상·죽은 사용자 / 조작된 요청 11종과 인자를 더 붙인 호출·클라이언트가 보낸 서버 메시지 / join 전 요청·빈도 초과(소비 의도와 버킷 공유) / RPC 구성·요청 검증·알림 검증 규칙), `tests/unit/treat_target_test.gd`(대상 후보 선택: 가장 가까운 플레이어, 사거리, 바라보는 방향과 원뿔 경계, 제외 목록, 동률, 잘못된 미러 행과 인자 / 키 등록·설정 검증 / HUD 줄, 결과 문장, 알림 문구). 고친 기존 테스트: `tests/integration/inventory_net_test.gd`의 RPC 목록에 새 RPC 셋 추가.

### 14.28 아이템 건네기(P2-T14, docs/00 ADR-020)

> **P2-T15에서 철회됨(사용자 결정 2026-11-16, docs/00 ADR-021, §14.29).** 이 절은 기록으로 남긴다. 지금의 코드와 다른 부분은 다음과 같다.
> - **없어진 것**: 서버 규칙 `ServerWorld.try_hand_over_item`과 이벤트 `item_handed_over`, 사유 코드 `target_is_self`·`target_inventory_full`, 설정 `GameplaySettings.hand_over_range_m`, RPC 셋(`_rpc_request_hand_over`, `_rpc_hand_over_result`, `_rpc_hand_over_notice`)과 `InventoryNetModule`의 건네기 API(`request_hand_over`, `hand_over_result`, `hand_over_seen`, `validate_hand_over_request`, `is_valid_hand_over_notice`), 클라이언트의 건네기 보조 키·수량 설정(`hand_over_modifier_key`, `hand_over_quantity`)·`UseMode.HAND_OVER`·HUD 대상 줄의 "건네기 [Ctrl+…]"·결과와 알림 문구, 테스트 `hand_over_net_test.gd`·`hand_over_presentation_test.gd`와 `hand_over_test.gd`의 규칙 부분.
> - **남은 것**: 트랜잭션 `InventoryService.transfer_item`(아래 "서버 트랜잭션" 항 그대로)과 그 복제(`item_transferred` → 두 소유자에게만), 훅 `ServerSystem.player_is_dead`·`ServerWorld.is_player_dead`, 대상 사유 코드 셋(`target_unavailable`, `target_dead`, `target_too_far`: 치료·먹여 주기가 쓴다). `transfer_item`을 부르는 플레이어 의도는 없다: 서버 규칙용 진입점으로만 남았다. 단위 테스트는 `tests/unit/item_transfer_test.gd`(`hand_over_test.gd`의 트랜잭션 부분), 복제 테스트는 `ground_transfer_net_test.gd::test_a_server_rule_that_transfers_reaches_both_owners_only`.

사용자 결정(2026-11-15): "건네기도 추가". 들고 있는 아이템을 가까이 있는 다른 플레이어에게 건네면 그 아이템이 받는 쪽 인벤토리로 옮겨 가고, 받는 쪽은 그것을 보관했다가 나중에 쓴다. 먹여 주기(§14.27, ADR-019: 받는 쪽의 허기·갈증이 바로 내려가고 아이템은 없어진다)는 그대로이고, 건네기는 그것과 별개의 경로다: 건네기로는 누구의 허기·갈증·상처·감염도 바뀌지 않는다. 클라이언트는 아이템·대상 플레이어·수량만 지정하고 나머지는 모두 서버 상태에서 판정한다. 임시 가정은 docs/15 §14.5 P2-205~P2-212.

구성: `InventoryService.transfer_item`(트랜잭션), `ServerWorld.try_hand_over_item`(서버 규칙)과 `is_player_dead`, `ServerSystem.player_is_dead`(새 훅, `SurvivalService`가 구현, §14.5), `GameplaySettings.hand_over_range_m`, `InventoryNetModule`(건네기 의도 RPC와 결과, 건네기 알림, `item_transferred` 복제), 클라이언트 건네기 보조 키·HUD·문구. `network_service.gd`는 수정하지 않았다. `ItemConsumption`은 대상 사유 상수 셋(`target_unavailable`, `target_dead`, `target_too_far`)이 `ServerWorld`의 같은 상수를 가리키게 했을 뿐 동작은 그대로다(같은 뜻의 사유는 같은 코드 하나를 쓴다).

**프로토콜 변경 있음**: RPC 3개(`_rpc_request_hand_over`, `_rpc_hand_over_result`, `_rpc_hand_over_notice`)가 새로 생겨 `BuildInfo.PROTOCOL_VERSION`을 9로 올렸다. 기존 RPC와 메시지 형식, join 스냅샷 형식, 저장 스키마는 바뀌지 않았다.

#### 데이터

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `GameplaySettings.hand_over_range_m` | 2.5 | 건네는 플레이어와 받는 플레이어 사이의 최대 거리(m). 서버가 가진 두 위치 사이의 3차원 거리이고 경계(정확히 2.5m)는 허용한다. 치료 사거리(`treat_range_m`)와 값은 같지만 별도 설정이다 |
| `InventoryNetSettings.drop_intent_rate_per_sec` / `drop_intent_burst` | 4/s / 4 | 건네기 의도의 빈도 제한. **내려놓기 의도와 같은 버킷**을 쓴다(아래 "요청 검증") |
| `ClientPresentationSettings.hand_over_modifier_key` | Ctrl | 건네기 보조 키(클라이언트 전용) |
| `ClientPresentationSettings.hand_over_quantity` | 1 | 키를 한 번 누를 때 건네는 수량(클라이언트 전용. 서버는 1..묶음 수량이면 어떤 수량이든 받는다) |

아이템 정의는 바뀌지 않았다. 건넬 수 있는 종류를 제한하는 데이터는 없다: 모든 아이템을 건넬 수 있다.

#### 서버 트랜잭션(`InventoryService.transfer_item(from_inventory_id, item_instance_id, to_inventory_id, quantity) -> ActionResult`)

§14.17의 트랜잭션과 같은 규칙이다: 검사를 전부 마친 뒤에만 반영하고, 실패하면 사유 코드만 있고 아무것도 바뀌지 않으며, 성공하면 `transaction_committed`가 한 번 나온다.

- 실패 사유(검사 순서): `unknown_inventory`(주는 쪽) → `unknown_item` → `item_not_in_inventory` → `bad_quantity`(1 미만이거나 묶음 수량 초과) → `unknown_inventory`(받는 쪽) → `same_inventory`(주는 쪽과 받는 쪽이 같음) → `inventory_full`(받는 쪽에 전부 들어가지 않음) → `id_unavailable`(새 아이템 ID를 등록할 수 없음. 일어나지 않아야 하는 경우의 방어이고 오류 로그를 남긴다).
- **받는 쪽에서 들어가는 자리**:
  1. 받는 쪽이 가진 **같은 정의·같은 `condition`·같은 `quality`**의 묶음을 슬롯 번호가 작은 것부터 `max_stack`까지 채운다(`items_in_inventory`의 글자 순서가 아니라 숫자 순서: `slot_2`가 `slot_10`보다 먼저다).
  2. 그러고도 남은 수량은 받는 쪽의 첫 빈 슬롯에 **한 묶음**으로 들어간다(건넨 수량 ≤ 원래 묶음 ≤ `max_stack`이라 빈 칸은 하나면 된다).
  3. 남은 수량이 있는데 빈 슬롯이 없으면 **요청 전체를 거부**한다(`inventory_full`). 들어가는 만큼만 옮기는 일은 없다. 반대로 전부가 기존 묶음에 합쳐지면 빈 슬롯이 없어도 승인된다.
- **보존**: 주는 쪽에서 빠진 수량과 받는 쪽에 늘어난 수량이 항상 같다. 정의별 총수량은 어떤 경우에도(일부 건네기, 합치기, 넘침, 거부) 변하지 않는다. `condition`·`quality`가 다른 묶음끼리는 합치지 않으므로 단위의 상태가 평균되어 사라지지도 않는다.
- **아이템 인스턴스 ID**(docs/14 §1: 유일하고 재사용하지 않는다):

| 경우 | 받는 쪽에 생기는 것 | 주는 쪽 인스턴스 |
|---|---|---|
| 건넨 수량이 전부 기존 묶음에 합쳐짐, 주는 쪽에 남는 수량 있음 | 새 인스턴스 없음(받는 쪽 묶음의 수량만 증가) | 수량만 줄어듦 |
| 전부 합쳐짐, 주는 쪽 묶음이 0이 됨 | 새 인스턴스 없음 | 삭제되고 ID는 tombstone 처리(재사용 불가) |
| 남은 수량이 빈 슬롯으로, 주는 쪽 묶음이 0이 됨(묶음 전체를 건넴) | **주는 쪽 인스턴스가 그 ID 그대로** 받는 쪽으로 옮겨 감(수량 = 남은 수량) | 받는 쪽 것이 됨 |
| 남은 수량이 빈 슬롯으로, 주는 쪽에 남는 수량 있음(묶음의 일부를 건넴) | **새 ID의 새 인스턴스**(수량 = 남은 수량, `condition`·`quality`는 원래 묶음의 것) | 수량만 줄어듦 |

  두 묶음이 같은 ID를 갖는 경우는 없다. 새 ID는 상태를 바꾸기 전에 발급·등록한다.
- 성공 이벤트(JSON-safe) `item_transferred` = `{event_type, from_inventory_id, to_inventory_id, item_instance_id(주는 쪽 묶음), definition_id, quantity(옮긴 수량), remaining_quantity(주는 쪽 묶음에 남은 수량. 0 = 그 인스턴스가 주는 쪽 인벤토리를 떠남), received: [{item_instance_id, quantity}](받는 쪽에서 수량이 늘었거나 새로 들어온 인스턴스와 늘어난 수량. 위 1 → 2의 순서)}`.

#### 서버 규칙(`ServerWorld.try_hand_over_item(player_id, item_instance_id, target_player_id, quantity) -> ActionResult`)

줍기·내려놓기 래퍼(`try_pickup`, `try_drop_item`) 옆의 진입점이다. 아래 순서로 검사하고, 하나라도 걸리면 아무것도 바뀌지 않는다(아이템, 두 플레이어, 모든 시스템의 상태, ID 순번, tombstone, 트랜잭션·이벤트 모두).

| 순서 | 사유 코드 | 조건 |
|---|---|---|
| 1 | `not_online` | 건네는 쪽이 월드에 없음(모르는 플레이어, 오프라인, 캐릭터 없는 접속자) |
| 2 | `player_dead`, `player_resting` 등 | 건네는 쪽이 행동할 수 없음(`player_action_block_reason`: 죽은 캐릭터, 자는 플레이어는 먼저 일어나야 한다). 엎드린 채로는 건넬 수 있다 |
| 3 | `unknown_item` / `item_not_in_inventory` | 그 아이템이 없음 / 건네는 쪽이 들고 있지 않음(남의 것, 월드의 것). 네트워크 계층은 둘을 `item_not_in_inventory` 하나로 알린다 |
| 4 | `bad_quantity` | 수량이 1 미만이거나 그 묶음의 수량보다 많음 |
| 5 | `target_is_self` | 대상이 건네는 쪽 자신 |
| 6 | `target_unavailable` | 대상이 월드에 없음: 모르는 ID, 플레이어가 아닌 ID, 오프라인, 캐릭터 없는 접속자. **한 사유로 합쳤다**(§14.27과 같은 코드, 플레이어 ID가 존재하는지 떠볼 수 없게) |
| 7 | `target_dead` | 대상이 죽음(`ServerWorld.is_player_dead`) |
| 8 | `target_too_far` | 서버 위치 기준 거리 > `hand_over_range_m` |
| 9 | `target_inventory_full` | 받는 쪽 인벤토리에 전부 들어가지 않음(트랜잭션의 `inventory_full`. 요청자 자신의 인벤토리가 찼다는 줍기의 `inventory_full`과 구분하려고 코드를 따로 뒀다) |

순서의 뜻: 건네는 쪽이 그 아이템을 들고 있고 가진 만큼의 수량을 요청하기 전에는 대상에 대해 아무것도 보지 않는다(3·4가 5~9보다 앞). 소유 검사가 수량 검사보다 앞이라 남의 묶음에 몇 개가 있는지도 알 수 없다. 받는 쪽 인벤토리(9)는 가장 마지막, 곧 대상 바로 옆에서 건네려 한 경우에만 본다(8이 9보다 앞): 멀리 있는 플레이어의 인벤토리가 찼는지를 떠볼 수 없다. 접속 여부(6), 죽음(7), 거리(8)는 이미 공개된 사실이다.

- **모든 아이템**: 음식·물·붕대·치료제만이 아니라 사용 효과가 없는 아이템과 무기도 건넬 수 있다. 정의의 종류는 보지 않는다.
- **원자성**: 조건을 모두 검사한 뒤 `transfer_item` 한 번으로 확정한다. 트랜잭션이 아이템·수량 조건을 다시 검사하고 자리가 있는지를 정한다.
- **대상의 동의는 없다**: 받는 쪽은 거부할 수 없다. 자는·엎드린 대상도 받고, 받아도 깨지 않으며 자세가 바뀌지 않는다.
- **죽은 대상, 오프라인 대상, 캐릭터 없는 접속자**는 받을 수 없다. 죽은 캐릭터와 자는 플레이어, 캐릭터 없는 접속자는 건넬 수도 없다.
- 성공 이벤트 `{event_type: "item_handed_over", player_id(건넨 쪽), target_id, item_instance_id, definition_id, quantity, remaining_quantity, received, world_time}`. 서버 로그와 반환값으로만 쓰이고 그대로 복제되지 않는다.
- 생존 시스템이 없는 월드에서도 동작한다(그 월드에는 죽은 플레이어가 없다). `player_is_dead` 훅 덕분에 `ServerWorld`는 생존 시스템을 직접 알지 않는다.

#### 네트워크 메시지(`InventoryNetModule`에 추가, §14.17)

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_hand_over(request_id: int, item_instance_id: String, target_player_id: String, quantity: int)` | 0 reliable | 아래 "요청 검증" |
| S→요청자 | `_rpc_hand_over_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |
| S→받는 쪽·제3자 | `_rpc_hand_over_notice(notice: Dictionary)` | 0 reliable | 서버 발신만 수용, `InventoryNetModule.is_valid_hand_over_notice`: scope별 정확한 키, 서로 다른 두 플레이어 ID, 받는 쪽이 맞는지(대상 알림은 받는 플레이어만, 공개 알림은 건넨 쪽도 받는 쪽도 아닌 플레이어만), 대상 알림의 `definition_id`(snake_case, ≤ 64자)와 `quantity`(int ≥ 1) |

요청: 클라이언트는 의도만 보낸다(요청 번호, 들고 있는 아이템의 ID, 대상 플레이어 ID, 수량). 위치·거리·소유자·받는 쪽 슬롯을 싣는 인자는 없고, 건네는 쪽은 보낸 peer의 플레이어다. 인자를 더 붙인 호출은 엔진이 거부한다(테스트로 고정).

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 바뀌지 않고 `rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`·`quantity`가 int가 아님, 아이템 ID나 대상 ID가 String이 아님 | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_item_id` | 아이템 ID가 비었거나 64자 초과 | 보냄 |
| 5 | `bad_target_id` | 대상 ID가 비었거나 64자 초과(§14.27과 달리 빈 문자열은 허용하지 않는다: "자기 자신"이라는 뜻이 없다) | 보냄 |
| 6 | `bad_quantity` | `quantity` < 1 | 보냄 |
| 7 | `rate_limited` | peer별 토큰 버킷. **내려놓기 의도와 같은 버킷**(`drop_intent_rate_per_sec`/`drop_intent_burst`)을 쓴다: 둘 다 아이템을 인벤토리에서 내보내고 승인되면 바로 저장하므로, 한 peer가 일으킬 수 있는 저장 횟수를 한 허용량으로 묶는다. 소비·남에게 쓰기 버킷과는 별개다. 형식이 틀린 요청은 토큰을 쓰지 않는다 | 보냄 |
| 8 | 서버 규칙의 사유(위 표) | `unknown_item`은 `item_not_in_inventory`로 바꿔 알린다(§14.17 `public_reason`). 묶음 수량을 넘는 수량도 여기서 `bad_quantity`다 | 보냄 |

- 1~7은 `reject_intent`(횟수 + 경고 로그), 8은 정상 플레이에서 생길 수 있어 `count_rejection`(횟수만)이다.

**복제와 정보 공개**(ADR-009, ADR-020). 누가 무엇을 받는가:

| 받는 쪽 | 받는 것 | 그것으로 알게 되는 것 |
|---|---|---|
| 건넨 쪽(요청자) | 자기 인벤토리 변화: 묶음이 남으면 `_rpc_inventory_item_changed`(줄어든 묶음), 묶음이 떠났으면 `_rpc_inventory_items_removed`(그 ID). 이어서 결과 `(ok, reason)` | 건네졌는지. 받는 쪽 인벤토리의 내용은 받지 않는다(받는 쪽 묶음의 ID·수량·슬롯 모두). 단 `target_inventory_full`은 "상대가 이것을 이만큼 받을 자리가 없다"를, 승인은 "자리가 있었다"를 알려 준다(아래) |
| 받는 쪽 | 자기 인벤토리 변화: 수량이 늘었거나 새로 들어온 묶음마다 `_rpc_inventory_item_changed`(기존 소유자 전용 메시지를 그대로 쓴다. 미러는 같은 ID면 교체, 없으면 추가). 이어서 대상 알림 `{scope: "target", giver_id, receiver_id, definition_id, quantity, world_time}` | 누가 무엇을 몇 개 건넸는지(`quantity`는 건넨 수량이고 어느 묶음에 어떻게 나뉘었는지는 인벤토리 메시지에 있다) |
| 제3자(다른 접속자 전부) | 공개 알림 `{scope: "public", giver_id, receiver_id, world_time}` | "A가 B에게 무언가를 건넸다"는 사실뿐. 어떤 아이템인지, 몇 개인지, 두 사람의 인벤토리는 받지 않는다 |

- 인벤토리 메시지는 §14.17과 같이 트랜잭션이 확정되는 그 자리에서 나가고(건넨 쪽 것 먼저, 받는 쪽 것 다음), 그 뒤에 저장, 알림, 결과 순이다. 같은 채널이라 건넨 쪽은 결과보다 자기 인벤토리 변화를 먼저 받는다.
- 다른 플레이어의 인벤토리는 여전히 어떤 메시지로도 가지 않는다(§14.17). 각 소유자에게는 "지금 그 인벤토리에 있는" 인스턴스만 보낸다.
- 알림은 **확정된 건네기에만** 보낸다. 거부된 요청은 요청자 말고는 누구에게도 알리지 않는다(받는 쪽도 "누가 건네려다 실패했다"를 받지 않는다). 건넨 쪽은 알림을 받지 않는다(결과만). 알림에 거리·시야 제한은 없다(치료 알림과 같다).
- 치료 알림(`_rpc_treatment_notice`)을 재사용하지 않고 형제 RPC를 둔 이유: 제3자에게 "돌봤다"와 "건넸다"는 눈으로 구분되는 서로 다른 사실이고, 받는 쪽 알림의 필드가 다르며(`quantity`가 있고 `ok`·`reason`이 없다), 기존 알림의 형식과 엄격한 검증(정확한 키 목록)을 건드리지 않기 위해서다. 클라이언트 검증의 엄격함은 `is_valid_treatment_notice`와 같다.
- **남는 정보 경로**(사용자 확인 필요, docs/15 P2-210): 건네는 쪽은 결과로 받는 쪽 인벤토리에 대해 한 가지를 알게 된다: 그 아이템을 그 수량만큼 받을 자리가 있는지. 바로 옆(사거리 안)에서만 물을 수 있고, 승인되면 실제로 아이템이 넘어간다.

저장: 줍기·내려놓기와 같은 "주요 트랜잭션"이다(§14.17, docs/10 §5). 승인되면 결과를 보내기 전에 월드 전체를 저장한다. 저장은 항상 월드 전체를 한 번에 쓰므로 두 인벤토리 중 한쪽만 반영된 저장은 없다. 거부된 요청은 저장하지 않는다. 저장 스키마는 바뀌지 않았다: 옮겨 간 인스턴스는 `location_id`·`slot_id`만 다르고, 합쳐져 없어진 ID는 world_state `tombstones`에, 새 ID의 다음 순번은 `next_entity_sequence`에 들어간다.

클라이언트 표면(`InventoryNetModule`): `request_hand_over(item_instance_id, target_player_id, quantity) -> int`(요청 번호, 1부터. join 전이면 `NO_REQUEST`. 클라이언트에서 미리 판단하지 않는다), `signal hand_over_result(request_id, ok, reason)`, `signal hand_over_seen(notice)`(검증을 통과한 건네기 알림), `send_raw_hand_over_request(request_id, item_instance_id, target_player_id, quantity)`(테스트 전용), 순수 함수 `validate_hand_over_request`·`is_valid_hand_over_notice`. 받는 쪽 인벤토리 미러는 기존 `inventory_item_changed` 시그널로 바뀐다. 미러에는 권한이 없다.

클라이언트 표시(`scripts/presentation/`): **건네기 보조 키(`hand_over_modifier_key`, 기본 Ctrl)를 누른 채 사용 키(음식 F, 물 G, 붕대 B, 치료제 V)**를 누르면, 미러 인벤토리에서 그 종류의 첫 아이템을 `hand_over_quantity`개(기본 1. 미러의 묶음 수량보다 많이는 요청하지 않는다: `ConsumeIntentPolicy.hand_over_quantity`) "남에게 쓰기"와 같은 대상 후보(`TreatTargetPolicy`, §14.27)에게 건네 달라는 의도를 보낸다. 보조 키 둘의 뜻은 순수 함수 `ConsumeIntentPolicy.use_mode(kind, treat_other_held, hand_over_held)`가 정한다: 아무것도 누르지 않으면 자기 사용, Shift면 남에게 쓰기, Ctrl이면 건네기, **둘 다 누르면 건네기**(아무것도 소비하지 않는 쪽). 네 종류 어디에도 속하지 않는 아이템(개발용 `dev_test_item`, `dev_melee_pipe`)은 서버 규칙으로는 건넬 수 있지만 **클라이언트 입력이 아직 없다**(docs/15 P2-211). HUD의 대상 줄 끝에 건네기 키가 붙는다: "줄 대상: 이름 | 음식 [Shift+F] 물 [Shift+G] 붕대 [Shift+B] 치료제 [Shift+V] | 건네기 [Ctrl+F/G/B/V]". 결과는 사용 결과 자리에 문장으로 표시하고("건네기 승인", "건네기 거부: 상대의 소지품이 가득 찼습니다" 등), 받는 쪽·제3자가 받는 알림은 이벤트 로그에 한 줄로 남긴다("영희이(가) 나에게 Development Ration x2 건넴": 아이템 이름은 정의의 표시 이름이다. "영희 → 민수 물건 건넴"). 화면 설명은 docs/11 §2.12.

테스트: `tests/unit/hand_over_test.gd`(트랜잭션: 묶음 전체가 ID 그대로 옮겨 감, 일부는 새 ID의 새 인스턴스, 같은 정의 묶음에 합치기와 합쳐져 없어진 ID의 tombstone, `max_stack` 넘침이 빈 슬롯으로 가는 두 경우, 묶음을 슬롯 번호 순으로 채움, 자리가 없으면 전체 거부와 불변, `condition`·`quality`가 다른 묶음은 합치지 않음, 실패 사유마다 불변, 고정 seed로 300회 주고받으며 정의별 총수량 보존·슬롯·묶음 크기 불변식 / 규칙: 설정과 사유 코드, 일부 건네기와 그 뒤 받은 쪽이 먹기, 사용 효과가 없는 아이템·무기·치료제 건네기(건네받은 파이프가 받은 쪽의 근접 무기가 됨), 건네는 쪽과 아이템 검증(남의 것, 월드의 것, 없는 ID, 플레이어 ID, 수량 0·음수·초과·아주 큰 값, 모르는·오프라인·자는·죽은 건네는 쪽, 엎드린 건네는 쪽), 대상 검증(자기 자신, 없는 ID, 빈 ID, 좀비 ID, 인벤토리 ID, 오프라인, 사거리 경계와 설정, 사망), 캐릭터 없는 접속자, 자는·엎드린 대상과 깨우지 않음, 받는 쪽이 가득 찬 경우와 자리를 비운 뒤, 검사 순서, 거부마다 저장 문서 전체(`to_documents()`)가 그대로이고 트랜잭션·생존 이벤트 0개, 저장 → 재생성 → 로드 뒤 두 인벤토리·ID·tombstone과 이어서 건네기), `tests/integration/hand_over_net_test.gd`(서버 1 + 클라이언트 3, 실제 ENet: A가 B에게 음식 2개 → 서버와 세 미러의 인벤토리 일치, A는 자기 묶음 변화와 결과만, B는 자기 새 묶음과 대상 알림(키 목록 고정), C는 공개 알림만(키 목록 고정, 아이템·수량 단어 없음)이고 인벤토리·소유자 전용 메시지 0개, 치료 알림·생존 이벤트 0개, B가 받은 것을 먹음, 마지막 한 개가 B의 묶음에 합쳐지고 A는 묶음 삭제를 받음 / 묶음 전체·단일 아이템·넘침과 자는 받는 쪽 / 거부 11종과 불변, 알림·인벤토리 메시지 0개, 죽은 건네는 쪽 / 형식이 틀린 요청 17종과 인자를 더 붙인 호출, 형식은 맞지만 거짓인 요청(남의 아이템을 자기나 제3자에게, 다른 종류의 ID, 아주 큰 수량), 클라이언트가 보낸 서버 메시지 / join 전 요청, 빈도 초과와 내려놓기 버킷 공유·소비 버킷과의 분리 / 건네기 직후 저장, 거부는 저장하지 않음, 서버 재시작 → 재접속 뒤 두 미러 / RPC 구성·요청 검증·알림 검증 규칙), `tests/unit/hand_over_presentation_test.gd`(건네기 보조 키의 기본값·액션 등록·설정 검증(다른 모든 키와 달라야 함), 보조 키 조합의 뜻, 요청 수량, HUD 대상 줄, 결과 문장, 알림 문구). 고친 기존 테스트: 프로토콜 버전을 단언하는 통합 테스트 여섯(8 → 9), `tests/integration/inventory_net_test.gd`의 RPC 목록에 새 RPC 셋 추가, `tests/unit/treat_target_test.gd`의 HUD 대상 줄 기대값(건네기 키가 붙음. 설정을 바꿔 보는 경우의 보조 키는 Ctrl 대신 Alt).

### 14.29 아이템을 바닥에 두어 옮기기(P2-T15, docs/00 ADR-021)

사용자 결정(2026-11-16, 원문): "아이템을 단축키 눌러서 건네는 방식보다는 트레이드를 거는 방식이나 아이템을 땅이나 창고에 넣어서 옮기는 방식을 채택하고 지금부터 쭉 작업을 진행하고 마지막에 수치랑 규칙 조정을 하자". 한쪽이 단축키로 상대 인벤토리에 아이템을 넣던 건네기(§14.28)를 없애고, 아이템은 바닥에 내려놓고 줍는 것으로 옮긴다(거래는 §14.30, 보관함은 Phase 3). 이 티켓 뒤로는 어떤 클라이언트 요청도 받는 쪽의 동의 없이 다른 플레이어의 인벤토리에 아이템을 넣지 못한다. 먹여 주기·치료(§14.27)는 그대로다. 임시 가정은 docs/15 §14.6 P2-213~P2-225.

구성: `InventoryService`(`drop_item`의 수량, `try_pickup`의 합치기), `ServerWorld.try_drop_item`(수량 인자), `GameplaySettings.merge_stacks_on_pickup`, `InventoryNetModule`(내려놓기 의도의 수량, 일부 내려놓기와 합쳐진 줍기의 복제, 건네기 RPC 제거), `network_service.gd`(줍기 핸들러 세 줄, 아래 "줍기 복제"), 클라이언트 `InventorySelectionPolicy`(선택 커서와 내려놓을 수량), `WorldItemMarkers`(바닥 아이템 표시), `ClientView`·`ClientPresentationFormatter`·`ClientPresentationSettings`·`ClientInputActions`·`InputIntentMath`(키, HUD, 줍기 후보). 저장 스키마는 바뀌지 않았다.

**프로토콜 변경 있음**: 건네기 RPC 셋이 없어지고 내려놓기 의도에 인자가 하나 늘어 `BuildInfo.PROTOCOL_VERSION`을 10으로 올렸다. 서버→클라이언트 메시지 형식과 join 스냅샷 형식은 그대로다.

#### 데이터

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `GameplaySettings.merge_stacks_on_pickup` | true | 주운 아이템을 들고 있는 같은 종류 묶음에 먼저 합친다. false면 P2-T15 이전처럼 주운 아이템마다 빈 칸 하나를 쓴다 |
| `InventoryNetSettings.drop_intent_rate_per_sec` / `drop_intent_burst` | 4/s / 4 | 내려놓기 의도의 빈도 제한(값은 그대로, 건네기와 함께 쓰던 버킷이 내려놓기 전용이 됐다) |
| `ClientPresentationSettings.select_previous_key` / `select_next_key` | Z / X | 소지품 선택 커서를 앞·뒤 묶음으로(클라이언트 전용, 아무것도 보내지 않는다) |
| `ClientPresentationSettings.drop_key` / `drop_quantity` | Q / 1 | 선택한 묶음에서 한 번에 내려놓는 수량 |
| `ClientPresentationSettings.drop_stack_modifier_key` | Ctrl | 누른 채 내려놓기 키 = 선택한 묶음 전체 |
| `ClientPresentationSettings.drop_min_interval_sec` | 0.25 | 내려놓기 요청 사이의 클라이언트 쪽 최소 간격 |
| `ClientPresentationSettings.pickup_candidate_range_m` | 2.5 | HUD에 표시하고 줍기 키가 고르는 후보의 거리(미러 기준 제안. 서버는 `pickup_range_m`으로 따로 판정) |
| `ClientPresentationSettings.world_item_marker_*`, `world_item_label_*` | 상자 0.25m 등 | 바닥 아이템 임시 표시의 크기·색·라벨 |

아이템 정의는 바뀌지 않았다. 없어진 설정: `GameplaySettings.hand_over_range_m`, `ClientPresentationSettings.hand_over_modifier_key`·`hand_over_quantity`.

#### 서버 트랜잭션(`InventoryService`)

§14.17의 규칙 그대로다: 검사를 전부 마친 뒤에만 반영하고, 실패하면 사유 코드만 있고 아무것도 바뀌지 않으며, 성공하면 `transaction_committed`가 한 번 나온다.

**내려놓기** `drop_item(inventory_id, item_instance_id, cell_id, position, quantity = InventoryService.WHOLE_STACK)`:

| `quantity` | 동작 | 이벤트 |
|---|---|---|
| `WHOLE_STACK`(0, 기본값) 또는 묶음 수량과 같음 | 인스턴스 자체가 그 ID 그대로 월드로 간다(P2-T2와 같다) | `items_dropped`(형식 그대로) |
| 1 ≤ 수량 < 묶음 수량 | 들고 있는 묶음은 수량만 줄고, 내려놓은 수량이 **새 ID의 새 인스턴스**로 월드에 생긴다(`condition`·`quality`는 원래 묶음의 것). 두 묶음이 같은 ID를 갖는 경우는 없다 | `item_units_dropped` = `{event_type, inventory_id, item_instance_id(들고 있는 묶음), definition_id, quantity, remaining_quantity, world_item_instance_id(바닥의 새 인스턴스), cell_id, position: [x, y, z]}` |
| 그 밖(음수, 묶음 수량 초과) | 거부 | `bad_quantity` |

검사 순서: `unknown_inventory` → `unknown_item` → `item_not_in_inventory` → `bad_quantity` → `bad_cell`/`bad_position` → `id_unavailable`(새 ID를 등록할 수 없음. 일어나지 않아야 하는 경우의 방어). 소유 검사가 수량 검사보다 앞이라 남의 묶음에 몇 개가 있는지는 알 수 없다. 새 ID는 상태를 바꾸기 전에 발급·등록한다. 월드 셀(P3-1, §15.1): `ServerWorld.try_drop_item`은 `cell_id`로 놓는 위치의 셀(`cell_id_at`)을 넘기고, 일부를 내려놓아 생긴 새 인스턴스도 묶음 전체와 똑같이 그 셀의 색인(`WorldCellIndex`)과 그 셀의 저장 문서에 들어간다.

**줍기** `try_pickup(inventory_id, item_instance_id, actor_position)`(검사는 그대로: 인벤토리, 아이템, 월드에 있음, 사거리, 자리):

1. `merge_on_pickup`이 켜져 있으면 주운 수량을 들고 있는 **같은 정의·같은 `condition`·같은 `quality`** 묶음에 슬롯 번호가 작은 것부터 `max_stack`까지 채운다(`transfer_item`과 같은 규칙, 같은 계획 함수 `_plan_fills`).
2. 남은 수량이 있으면 **주운 인스턴스 자체가 그 ID 그대로** 첫 빈 슬롯에 남은 수량으로 들어간다.
3. 남은 수량이 있는데 빈 슬롯이 없으면 **전체를 거부**한다(`inventory_full`). 들어가는 만큼만 줍는 일은 없고, 바닥의 아이템은 그대로다. 반대로 전부가 기존 묶음에 합쳐지면 빈 슬롯이 없어도 승인된다.
4. 남은 수량이 0이면 주운 인스턴스는 삭제되고 그 ID는 tombstone 처리된다(재사용 불가).

- 이벤트 `item_picked_up` = `{event_type, item_instance_id(바닥에 있던 아이템), inventory_id, slot_id(그 인스턴스가 들어간 슬롯. **빈 문자열 = 전부 합쳐져 없어짐**), from_cell_id, definition_id, quantity(주운 수량), merged: [{item_instance_id, quantity}](수량이 늘어난 묶음과 늘어난 수량, 채운 순서)}`. 앞의 다섯 키는 Phase 1 그대로이고 뒤의 셋이 추가됐다.
- **보존**: 내려놓기·줍기 어느 경우에도(일부 내려놓기, 합치기, 넘침, 거부) 정의별 총수량은 변하지 않는다. `condition`·`quality`가 다른 묶음끼리는 합치지 않는다. 테스트는 고정 seed로 내려놓기·줍기 300회를 섞어 총수량·ID·슬롯·묶음 크기 불변식을 확인한다.
- 합치기를 줍기에 넣은 이유(P2-T14의 `transfer_item`만 합치던 것과 달라진 점): 아이템이 바닥을 거쳐 옮겨 가게 되면서 한 개씩 내려놓은 것을 한 개씩 주우면 칸이 낱개로 찬다. 합치지 않으면 "한 개 내려놓기"가 받는 쪽의 20칸을 금방 채운다. 그래서 기본값을 켰고, 끌 수 있게 설정으로 뒀다(docs/15 P2-216).

`ServerWorld.try_drop_item(player_id, item_instance_id, quantity = WHOLE_STACK)`: 검사는 그대로(접속 → 행동 가능: `player_dead`·`player_resting` → 트랜잭션)이고 수량만 넘긴다. 엎드린 채로는 내려놓을 수 있고 자는 플레이어는 먼저 일어나야 한다. `ServerWorld` 생성자가 `GameplaySettings.merge_stacks_on_pickup`을 `inventory.merge_on_pickup`에 넣는다.

#### 네트워크 메시지

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_drop(request_id: int, item_instance_id: String, quantity: int)` | 0 reliable | 아래 "요청 검증" |

그 밖의 RPC(결과, 월드 아이템 추가, 소유자 인벤토리 메시지 둘, 줍기)는 형식이 그대로다. 없어진 RPC: `_rpc_request_hand_over`, `_rpc_hand_over_result`, `_rpc_hand_over_notice`. `InventoryNetModule`의 RPC는 열 개다(테스트가 목록 전체를 고정한다): 내려놓기·소비·남에게 쓰기의 요청과 결과 여섯, 치료 알림, 월드 아이템 추가, 소유자 인벤토리 메시지 둘.

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 바뀌지 않고 `rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`·`quantity`가 int가 아니거나 아이템 ID가 String이 아님 | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_item_id` | 아이템 ID가 비었거나 64자 초과 | 보냄 |
| 5 | `bad_quantity` | `quantity` < 0(0은 "묶음 전체") | 보냄 |
| 6 | `rate_limited` | peer별 토큰 버킷(내려놓기 버킷) | 보냄 |
| 7 | `player_dead` | 요청자가 살아 있지 않음 | 보냄 |
| 8 | 트랜잭션·규칙의 사유(`item_not_in_inventory`, `bad_quantity`(묶음 수량 초과), `player_resting`, `not_online` 등) | `unknown_item`은 `item_not_in_inventory`로 바꿔 알린다 | 보냄 |

위치·소유자·받을 사람을 싣는 인자는 없고, 인자를 더 붙인 호출은 엔진이 거부한다(테스트로 고정). 예전 프로토콜의 건네기 RPC를 보내는 호출도 엔진이 거부한다(테스트로 고정).

**복제와 정보 공개**(ADR-009):

| 서버에서 확정된 사실 | 소유자에게 | 접속 중인 모든 peer에게 |
|---|---|---|
| `items_dropped`(묶음 전체) | `_rpc_inventory_items_removed`(§14.17 그대로) | `_rpc_world_items_added` |
| `item_units_dropped`(묶음의 일부) | `_rpc_inventory_item_changed`(줄어든 묶음) 먼저 | 이어서 `_rpc_world_items_added`(새 아이템: 정의 ID, 수량, 위치) |
| `item_picked_up`, 합쳐진 묶음 있음 | 늘어난 묶음마다 `_rpc_inventory_item_changed`(`InventoryNet`). 이어서 `NetworkService`의 기존 메시지 | `_rpc_world_item_removed`(`NetworkService`, 그대로) |

- **줍기 복제**: 줍기 RPC와 그 복제는 동결된 `network_service.gd` 안에 있다(§14.17). 합쳐져 없어진 인스턴스에는 `_rpc_inventory_item`으로 보낼 것이 없으므로, 핸들러가 "그 아이템이 아직 있을 때만" 보내게 **세 줄을 고쳤다**(동결 이후 두 번째 수정. 메시지 형식·순서·저장 시점은 그대로다). 늘어난 묶음은 `InventoryNet`이 `transaction_committed`를 듣고 그 자리에서 소유자에게 보내므로 `NetworkService`의 메시지보다 먼저 도착한다. 클라이언트 미러에는 합쳐져 없어진 아이템이 들어오지 않는다.
- 바닥의 아이템은 접속 중인 모든 클라이언트가 거리·시야 제한 없이 받는다(정의 ID, 수량, 위치). 누가 내려놓았는지는 없다. 인벤토리 변화는 소유자에게만 간다. 건네기에 있던 "A가 B에게 물건을 건넸다" 알림은 없어졌고, 내려놓기·줍기에는 알림이 없다(바닥에 생기고 없어지는 것이 곧 모두가 보는 사실이다).
- **누구나 줍는다**: 바닥에 놓인 아이템은 받을 사람이 정해져 있지 않다. 사거리 안의 누구든 먼저 요청한 쪽이 줍는다. 받을 사람을 보장하려면 거래(§14.30)를 쓴다.

저장: 내려놓기 의도는 승인되면 결과를 보내기 전에 월드 전체를 저장한다(§14.17 그대로, 한 개씩 내려놓아도 매번). 줍기도 그대로다. 저장 스키마는 바뀌지 않았다: 새 인스턴스는 일반 아이템이고, 합쳐져 없어진 ID는 world_state `tombstones`에, 새 ID의 다음 순번은 `next_entity_sequence`에 들어간다.

클라이언트 표면(`InventoryNetModule`): `request_drop(item_instance_id, quantity = InventoryService.WHOLE_STACK) -> int`, `send_raw_drop_request(request_id, item_instance_id, quantity = WHOLE_STACK)`(테스트 전용), `validate_drop_request(request_id, item_instance_id, quantity = WHOLE_STACK)`. 시그널은 그대로다.

#### 클라이언트 표시(`scripts/presentation/`)

- **선택 커서**(`InventorySelectionPolicy`, 순수 함수): 미러 인벤토리의 묶음을 슬롯 번호 순으로 놓고(미러 자체는 도착 순서다) 커서가 그중 하나를 가리킨다. `step`(앞·뒤, 양끝에서 돈다), `resolve`(미러가 바뀐 뒤: 가리키던 묶음이 남아 있으면 그대로, 없어졌으면 같은 자리의 묶음, 아무것도 없으면 선택 없음), `drop_quantity`(보조 키가 눌렸으면 `WHOLE_STACK`, 아니면 `drop_quantity`와 미러 수량 중 작은 값, 보낼 것이 없으면 `NOTHING_TO_DROP`). 커서는 클라이언트에만 있고 서버에는 "선택" 개념이 없다.
- **입력**: 선택 키(Z/X)는 커서만 옮긴다. 내려놓기 키(Q)는 선택한 묶음의 ID와 수량을 보낸다(Ctrl을 누르고 있으면 묶음 전체). 선택한 것이 없으면 요청 없이 "내려놓을 아이템이 없습니다"를 표시한다. 줍기 키(E)는 HUD에 표시된 후보를 요청하고, 후보가 없으면 요청 없이 "가까이에 주울 것이 없습니다"를 표시한다(이전에는 거리와 무관하게 가장 가까운 아이템을 요청했다). 내려놓기·줍기의 서버 결과를 사용 결과 자리에 문장으로 표시한다.
- **HUD 소지품 목록**(`build_inventory_lines`): 종류별 합계 대신 묶음마다 한 줄이다. 첫 줄 "소지품 (N) | 선택 [Z/X] 내려놓기 [Q] 묶음째 [Ctrl+Q]", 이어서 "> 이름 x수량"(선택된 묶음) 또는 "  이름 x수량". 줄 수(`hud_inventory_line_count`, 6)를 넘으면 커서 주변만 보이고 "... 위 N개"·"... 아래 N개"가 붙는다. 마지막 줄은 줍기 후보 "줍기 [E]: 이름 x수량" 또는 "줍기 [E]: 가까이에 없음".
- **바닥 아이템 표시**(`WorldItemMarkers`): 미러의 월드 아이템마다 임시 상자 하나와 그 위의 라벨(표시 이름 x수량, 카메라를 향한다)을 둔다. 미러가 바뀌면 만들고, 고치고, 없앤다. 거리 제한·가림 처리·겹침 정리는 없다.
- **줍기 후보**(`InputIntentMath.nearest_world_item_id(origin, world_items, max_distance_m)`): 미러에서 본인 위치로부터 `pickup_candidate_range_m` 안의 가장 가까운 아이템. 제안일 뿐이고 서버가 자기 위치로 다시 판정한다.
- **키 겹침 검사**: `ClientPresentationSettings.validate()`가 이 Resource의 키 열한 개가 서로 다른지 검사하고, `keys_shared_with(camera)`가 이동·줍기 키(`CameraSettings`)와 겹치는 설정 이름을 돌려준다(`ClientView`가 시작할 때 오류 로그로 남긴다).

화면 설명은 docs/11 §2.13.

테스트: `tests/unit/ground_transfer_test.gd`(일부 내려놓기의 새 인스턴스·ID·이벤트·보존, 묶음 전체 세 가지 표현, 거부 사유와 불변, 줍기 합치기·넘침·가득 참·`condition`/`quality`·끄기 설정, 고정 seed 300회, A가 한 개씩 내려놓고 B가 주워 한 묶음이 됨, 누가 무엇을 내려놓을 수 있는지, 건네기 규칙·설정이 없음, 저장 → 재생성 → 로드), `tests/unit/item_transfer_test.gd`(`transfer_item` 트랜잭션: P2-T14의 것을 옮겼다), `tests/integration/ground_transfer_net_test.gd`(서버 1 + 클라이언트 3, 실제 ENet: 한 개 내려놓기 → 세 미러의 월드 아이템과 소유자 한정 인벤토리 메시지, 줍기 합치기와 미러, 넘침, 제3자는 인벤토리 메시지 0개 / 조작된 수량 10종·거짓 요청 7종·인자를 더 붙인 호출·자는·죽은 요청자 / 건네기 RPC가 없고 보내도 아무 일도 없음, 먹여 주기와 내려놓기는 남의 인벤토리에 넣지 않음 / 서버 규칙의 `transfer_item` 복제 / 저장·서버 재시작·재접속 / RPC 목록과 요청 검증), `tests/integration/ground_transfer_view_test.gd`(실제 클라이언트 세션의 `ClientView`: 바닥 아이템 표시와 미러 추종, HUD 목록·커서·줍기 후보, 실제 입력 액션으로 선택·내려놓기(한 개/묶음 전체)·줍기), `tests/unit/ground_transfer_presentation_test.gd`(커서 순서·이동·유지, 내려놓을 수량, 키 설정·액션·검증·겹침, HUD 목록과 창, 줍기 후보와 문구, 결과 문장, 표시 노드). 고친 기존 테스트는 docs/15 §14.6에 적었다.

### 14.30 거래 요청(P2-T16, docs/00 ADR-022)

사용자 결정(2026-11-16): 아이템을 넘기는 방법의 하나로 "트레이드를 거는 방식"을 채택한다. 가까이 있는 두 플레이어가 요청 → 수락 → 제안 → 양쪽 확정을 거쳐 아이템을 교환하고, 양쪽이 확정하기 전에는 아무것도 옮겨 가지 않는다. 클라이언트는 의도만 보내고(상대 ID, 세션 ID, 자기 소지품의 묶음 ID와 수량, 자기가 본 제안의 revision), 거리·상태·소유·자리는 모두 서버 상태에서 판정한다. 임시 가정은 docs/15 §14.7 P2-226~P2-245.

구성: `scripts/domain/trade/`(`TradeService`: ServerSystem `trade`, `TradeSession`: 세션 상태, `TradeSettings`: `data/tuning/trade_settings.tres`), `InventoryService.exchange_items`(교환 트랜잭션), `TradeNetModule`(NetModule, 노드 이름 `TradeNet`: 의도 RPC 다섯, 결과, 세션 상태, 완료 알림)와 `TradeNetSettings`(`data/tuning/trade_net_settings.tres`), `ClientTradeState`(클라이언트 미러), `InventoryNetModule`(교환의 소유자 한정 복제 `_replicate_exchanged`, `flush_pending_save`), 클라이언트 `TradeIntentPolicy`·거래 키·HUD 블록·문구. 조립은 `ServerComposition`에서만 한다: `create_world`가 `TradeService`를 마지막 시스템으로 등록하고 `InventoryService.transaction_committed`를 `TradeService.on_inventory_transaction`에 연결하며, `install_net_modules`가 `TradeNetModule`을 마지막 모듈로 넣는다. `CompositionConfig`에 `trade`, `trade_net` 필드가 추가됐다(`validate()`에 포함). **`network_service.gd`는 수정하지 않았다**(§14.5의 공개 헬퍼만 쓴다). 저장 스키마는 바뀌지 않았다.

**프로토콜 변경 있음**: RPC 여덟 개가 새로 생겨 `BuildInfo.PROTOCOL_VERSION`을 11로 올렸다. 기존 RPC와 메시지 형식은 그대로다(join 스냅샷의 `modules.TradeNet` 조각은 빈 객체).

#### 데이터

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `TradeSettings.request_range_m` | 2.5 | 거래를 요청할 수 있는 최대 거리(m). 서버가 가진 두 위치 사이의 3차원 거리, 경계 포함 |
| `TradeSettings.session_range_m` | 4.0 | 대기 중인 요청과 열린 세션이 유지되는 최대 거리. 이보다 멀어지면 취소된다. `request_range_m` 이상이어야 한다(한 걸음 움직였다고 세션이 끊기지 않게 한 여유) |
| `TradeSettings.request_timeout_sec` | 20 | 응답 없는 요청이 취소되는 시간(행동 시간 = 실제 초, §14.16) |
| `TradeSettings.session_idle_timeout_sec` | 120 | 열린 세션에서 승인된 동작(제안 변경, 확정, 확정 취소)이 없으면 취소되는 시간 |
| `TradeSettings.max_offer_entries` | 8 | 한쪽 제안에 올릴 수 있는 묶음 수(프로토콜 상한 `ClientTradeState.MAX_OFFER_ENTRIES` = 32) |
| `TradeSettings.max_pending_events` | 256 | 네트워크 모듈이 가져가기 전까지 쌓아 두는 세션 이벤트 수 |
| `TradeNetSettings.trade_intent_rate_per_sec` / `trade_intent_burst` | 8/s / 8 | 거래 의도 다섯 종류가 함께 쓰는 peer별 토큰 버킷 |
| `ClientPresentationSettings.trade_request_key` 등 | T, Y, N, O, P | 거래 키(클라이언트 전용, 아래 "클라이언트 표시") |

#### 교환 트랜잭션(`InventoryService.exchange_items(first_inventory_id, first_gives, second_inventory_id, second_gives) -> ActionResult`)

두 인벤토리가 서로 아이템을 주는 **하나의** 트랜잭션이다. `first_gives`·`second_gives`는 `[{item_instance_id: String, quantity: int}]`(주는 인벤토리가 들고 있는 묶음과 1..묶음 수량). 한쪽이 빈 배열이면 선물이고, 둘 다 비면 거부한다. §14.17의 규칙 그대로 검사를 전부 마치고 계획을 세운 뒤에만 반영하며, 실패하면 사유 코드만 있고 아무것도 바뀌지 않는다(아이템, ID 순번, tombstone, 시그널 모두).

- **보존**: 한쪽에서 나간 수량이 그대로 다른 쪽에 들어간다. 정의별 총수량은 어떤 경우에도 변하지 않는다.
- **자리 판정은 "나갈 것이 나간 뒤"**: 묶음 전체를 내주면 그 칸이 비고, 들어오는 묶음이 그 칸을 쓸 수 있다. 그래서 칸이 꽉 찬 두 인벤토리도 묶음 전체끼리는 맞바꿀 수 있다. 한쪽이라도 들어올 것을 다 받지 못하면 교환 전체를 거부한다(`first_inventory_full` / `second_inventory_full`: 어느 쪽인지가 사유에 있다).
- **들어오는 수량이 가는 자리**(`transfer_item`·`try_pickup`과 같은 규칙): 받는 쪽의 같은 정의·같은 `condition`·같은 `quality` 묶음을 슬롯 번호 순으로 `max_stack`까지 채운다(자기가 일부를 내준 묶음의 남은 부분, 이 교환에서 먼저 들어온 묶음도 포함). 남은 수량은 가장 낮은 빈 칸에 한 묶음으로 들어간다.
- **아이템 인스턴스 ID**(제안에 올린 묶음마다):

| 경우 | 받는 쪽에 생기는 것 | 주는 쪽 인스턴스 |
|---|---|---|
| 전부 기존 묶음에 합쳐짐, 주는 쪽에 남는 수량 있음 | 새 인스턴스 없음 | 수량만 줄어듦 |
| 전부 합쳐짐, 묶음 전체를 내줌 | 새 인스턴스 없음 | 삭제되고 ID는 tombstone 처리 |
| 남은 수량이 빈 칸으로, 묶음 전체를 내줌 | 주는 쪽 인스턴스가 그 ID 그대로 옮겨 감 | 받는 쪽 것이 됨 |
| 남은 수량이 빈 칸으로, 주는 쪽에 남는 수량 있음 | 새 ID의 새 인스턴스(`condition`·`quality`는 원래 묶음의 것) | 수량만 줄어듦 |

  새 ID는 상태를 바꾸기 전에 모두 발급·등록한다. 두 묶음이 같은 ID를 갖는 경우는 없다.
- 실패 사유(검사 순서): `unknown_inventory` → `same_inventory` → 제안 항목마다(첫 제안, 이어서 둘째 제안) `bad_offer`(항목 형식) → `unknown_item` → `item_not_in_inventory` → `bad_quantity` → `duplicate_item`(한 제안에 같은 묶음이 두 번) → `nothing_to_exchange` → `first_inventory_full` / `second_inventory_full` → `id_unavailable`. 소유 검사가 수량 검사보다 앞이다.
- 성공 이벤트(JSON-safe, `transaction_committed`로 **한 번**) `items_exchanged` = `{event_type, sides: [첫째, 둘째]}`, 각 side = `{inventory_id, gave: [{item_instance_id, definition_id, quantity}], removed_item_instance_ids: [그 인벤토리에 있다가 없어진 ID], changed_item_instance_ids: [지금 그 인벤토리에 있고 전에 없었거나 수량이 달라진 ID, 슬롯 순서]}`.

#### 거래 규칙(`TradeService`, system id `trade`)

세션(`TradeSession`): `session_id`(서버 실행 중 1부터 증가, 재사용하지 않음), `requester_id`·`target_id`, `phase`(`requested` → `open` → `closed`), `revision`(어느 쪽이든 제안이 바뀔 때마다 +1), 양쪽 `offers`(`[{item_instance_id, definition_id, quantity}]`)와 `confirmed`, 끝났을 때 `outcome`(`completed` / `cancelled`)·`cause`·`by_player_id`. 저장하지 않는다.

공개 API(모두 `ActionResult`, 성공 `event`는 세션 사전 `TradeSession.to_dict()`):

| 메서드 | 동작 |
|---|---|
| `request_trade(world, requester_id, target_id)` | 요청을 만든다(아래 "요청 검사") |
| `accept(world, player_id, session_id)` | 요청받은 쪽이 수락해 세션을 연다. 실패 `no_such_request`(그 ID의 대기 중인 요청이 자기에게 온 것이 아님. 요청한 쪽·제3자·이미 열린 세션 포함) |
| `cancel(world, player_id, session_id)` | 당사자가 물러난다: 요청받은 쪽이면 거절(`declined`), 요청한 쪽이면 철회(`withdrawn`), 열린 세션이면 취소(`cancelled`). 당사자의 상태와 무관하게 항상 된다. 실패 `not_in_session` |
| `set_offer(world, player_id, session_id, item_instance_id, quantity)` | 자기 제안에 묶음을 올리거나 수량을 바꾸거나(1..묶음 수량) 뺀다(0). 누구의 제안인지는 인자가 아니다: 항상 호출한 쪽의 것이다 |
| `set_confirmed(world, player_id, session_id, revision, wanted)` | 지금 제안(`revision`)을 확정하거나 확정을 푼다. 양쪽이 확정되면 그 자리에서 교환한다 |
| `session_of(player_id)`, `session_count()`, `drain_events()` | 조회와 네트워크 읽기 표면 |

요청 검사(순서대로, 먼저 걸린 것 하나. 거부되면 아무것도 바뀌지 않는다):

| 순서 | 사유 코드 | 조건 |
|---|---|---|
| 1 | `not_online` | 요청하는 쪽이 월드에 없음(모르는 플레이어, 오프라인, 캐릭터 없는 접속자) |
| 2 | `player_dead`, `player_resting` | 요청하는 쪽이 행동할 수 없음 |
| 3 | `already_trading` | 요청하는 쪽이 이미 요청·세션에 있음. 단 **자기에게 요청한 상대에게 요청하면 그 요청의 수락으로 처리한다** |
| 4 | `target_is_self` | 자기 자신 |
| 5 | `target_unavailable` | 대상이 월드에 없음(모르는 ID, 플레이어가 아닌 ID, 오프라인, 캐릭터 없는 접속자: 한 사유) |
| 6 | `target_dead` | 대상이 죽음 |
| 7 | `target_too_far` | 서버 위치 기준 거리 > `request_range_m` |
| 8 | `target_resting` | 대상이 자는 중(행동할 수 없음). 자는 플레이어는 응답할 수 없으므로 요청받지 않는다 |
| 9 | `target_busy` | 대상이 다른 요청·세션에 있음 |

순서의 뜻: 누가 자는지·거래 중인지는 사거리 안에서만 알 수 있다(7이 8·9보다 앞). 엎드린 플레이어는 요청할 수도 받을 수도 있다.

제안 검사(`set_offer`): 당사자인지(`not_in_session`) → 세션이 열렸는지(`session_not_open`) → 양쪽 상태(아래 "취소", 걸리면 세션을 취소하고 `session_cancelled`) → 수량 0이면 자기 제안에 그 묶음이 있는지(`not_in_offer`) / 아니면 아이템 존재(`unknown_item`) → 자기가 들고 있는지(`item_not_in_inventory`) → 1 ≤ 수량 ≤ 묶음(`bad_quantity`) → 바뀌는 것이 있는지(`offer_unchanged`) → 새 묶음이면 `max_offer_entries` 이내인지(`offer_full`). 승인되면 `revision` +1, **양쪽 확정 해제**. 상대의 묶음 ID를 넣어 "빼기"를 보내도 `not_in_offer`일 뿐 상대의 제안은 바뀌지 않는다.

확정 검사(`set_confirmed`, `wanted` = true): 당사자·열린 세션·양쪽 상태 → `revision`이 세션의 것과 같은지(`stale_offer`: 자기가 보지 못한 제안은 확정되지 않는다) → 이미 확정했는지(`already_confirmed`) → 양쪽 제안이 모두 비었는지(`nothing_offered`) → 올린 묶음이 아직 다 있는지(없으면 제안을 고치고 `offer_changed`). 확정을 푸는 쪽(`wanted` = false)은 `not_confirmed`만 본다. 상대의 확정을 대신 하는 인자는 없다.

교환: 양쪽이 확정된 그 호출 안에서 `exchange_items`를 한 번 부른다(요청한 쪽이 첫째 인벤토리).

| 결과 | 세션 | 호출한 쪽이 받는 것 |
|---|---|---|
| 성공 | `closed`, `outcome` = `completed` | 성공(닫힌 세션) |
| 한쪽이 받을 자리가 없음 | **열린 채로 남는다.** 양쪽 확정 해제, `revision` 그대로. 이벤트 `exchange_failed`(`cause` = `inventory_full`, `by_player_id` = 자리가 없는 쪽) | `inventory_full`(자기 쪽) 또는 `other_inventory_full`(상대 쪽) |

**제안은 인벤토리를 따라간다**: 제안에 올려도 아이템은 잠기지 않는다(먹거나 내려놓을 수 있다). 인벤토리 트랜잭션이 확정될 때마다(`on_inventory_transaction`) 열린 세션의 제안을 다시 맞춘다: 올린 묶음이 인벤토리를 떠났으면 제안에서 빼고, 수량이 줄었으면 제안 수량을 낮추고, 그때 `revision` +1·양쪽 확정 해제·이벤트 `offer_adjusted`. 묶음이 늘기만 한 경우는 건드리지 않는다.

**취소**(아무것도 옮기지 않고, 양쪽에 `cause`와 `by_player_id`를 알린다). 상태 검사는 매 서버 틱(`step`)과 모든 의도 처리 직전에 한다:

| `cause` | 조건 | `by_player_id` |
|---|---|---|
| `declined` / `withdrawn` / `cancelled` | 당사자의 `cancel`(요청받은 쪽 / 요청한 쪽 / 열린 세션) | 그 플레이어 |
| `too_far` | 두 위치 사이 거리 > `session_range_m` | "" |
| `player_dead` | 한쪽이 죽음(`ServerWorld.is_player_dead`) | 죽은 쪽 |
| `player_resting` | 한쪽이 자는 중(행동 차단 사유 코드 그대로: 다른 차단 사유가 생기면 그 코드가 `cause`가 된다) | 그 플레이어 |
| `disconnected` | 한쪽이 월드를 떠남(`on_player_offline` 훅에서 즉시, 틱을 기다리지 않는다) | 떠난 쪽 |
| `new_character` | 한쪽의 새 캐릭터가 시작됨(`on_character_started` 훅) | 그 플레이어 |
| `request_timeout` | 요청 후 `request_timeout_sec`가 지남 | "" |
| `idle_timeout` | 마지막 승인된 동작 후 `session_idle_timeout_sec`가 지남(거부된 요청은 시간을 되돌리지 않는다) | "" |

죽은 캐릭터의 소지품은 기존 규칙대로 죽은 자리에 떨어진다(ADR-012). 상대에게 넘어가지 않는다.

이벤트(`drain_events`, JSON-safe): `{event_type: "trade_session_changed", change, session, world_time}`. `change`는 `requested`, `opened`, `offer_changed`, `offer_adjusted`, `confirmed`, `unconfirmed`, `exchange_failed`, `closed` 중 하나다. 완료를 일으킨 확정은 `confirmed` 없이 `closed` 하나만 낸다.

#### 네트워크 메시지(`TradeNetModule`, 모두 채널 0 reliable)

| 방향 | RPC | 받는 쪽 검증 |
|---|---|---|
| C→S | `_rpc_request_trade(request_id: int, target_player_id: String)` | 아래 "요청 검증" |
| C→S | `_rpc_request_trade_accept(request_id: int, session_id: int)` | 〃 |
| C→S | `_rpc_request_trade_cancel(request_id: int, session_id: int)` | 〃 |
| C→S | `_rpc_request_trade_offer(request_id: int, session_id: int, item_instance_id: String, quantity: int)` | 〃 |
| C→S | `_rpc_request_trade_confirm(request_id: int, session_id: int, revision: int, confirmed: bool)` | 〃 |
| S→요청자 | `_rpc_trade_result(request_id: int, ok: bool, reason: String)` | 서버 발신만 수용, 타입, `request_id` ≥ 0, `reason` 길이 ≤ 64, `ok`일 때만 `reason`이 빈 문자열 |
| S→당사자 | `_rpc_trade_state(state: Dictionary)` | 서버 발신만 수용, `ClientTradeState.is_valid_state`(정확한 키, 받는 쪽이 두 당사자 중 하나) |
| S→제3자 | `_rpc_trade_notice(notice: Dictionary)` | 서버 발신만 수용, `ClientTradeState.is_valid_notice`(정확한 키, 받는 쪽이 당사자가 아님) |

의도에는 세션 ID가 실린다: 끝난 세션을 향해 늦게 도착한 의도가 그 플레이어의 다음 세션에 적용되지 않게 하기 위해서다. 행위자는 항상 보낸 peer의 플레이어이고, "누구의 제안·확정인지"나 위치·거리·인벤토리 내용을 싣는 인자는 없다. 인자를 더 붙인 호출은 엔진이 거부한다(테스트로 고정).

요청 검증(순서대로, 먼저 걸린 것 하나. 거부되면 서버 상태는 바뀌지 않고 `rejected_intent_count(reason)`이 1 오른다):

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 전송 |
|---|---|---|---|
| 1 | `not_joined` | join 핸드셰이크를 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | 인자 타입이 틀림(`request_id`·`session_id`·`quantity`·`revision`은 int, ID는 String, `confirmed`는 bool) | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_target_id` / `bad_session_id` / `bad_item_id` / `bad_quantity` / `bad_revision` | 대상 ID가 비었거나 64자 초과 / `session_id` < 1 / 아이템 ID가 비었거나 64자 초과 / `quantity` < 0 / `revision` < 0 | 보냄 |
| 5 | `rate_limited` | peer별 토큰 버킷(다섯 의도 공용) | 보냄 |
| 6 | 규칙의 사유(위 표들) | `unknown_item`은 `item_not_in_inventory`로 바꿔 알린다 | 보냄 |

1~5는 `reject_intent`(횟수 + 경고 로그), 6은 정상 플레이에서 생길 수 있어 `count_rejection`(횟수만)이다.

**복제와 정보 공개**(ADR-009, ADR-022). 누가 무엇을 받는가:

| 받는 쪽 | 받는 것 | 받지 않는 것 |
|---|---|---|
| 두 당사자 | 세션이 바뀔 때마다 **자기 쪽에서 본** 세션 상태: `{session_id, phase, requester_id, target_id, revision, my_offer: [{item_instance_id, definition_id, quantity}], their_offer: [{definition_id, quantity}], my_confirmed, their_confirmed, change, outcome, cause, by_player_id, world_time}`. 교환이 일어나면 그보다 먼저 자기 인벤토리 변화(`InventoryNet`의 소유자 전용 메시지: 빠진 ID, 이어서 들어오거나 달라진 묶음) | 상대 묶음의 인스턴스 ID·슬롯, 상대 인벤토리의 다른 내용. 단 `other_inventory_full`은 "상대가 이것을 받을 자리가 없다"를 알려 준다 |
| 제3자(다른 접속자 전부) | 거래가 **완료됐을 때에만** 알림 `{player_ids: [a, b](ID 순), world_time}` | 요청·수락·거절·제안·확정·취소와 그 사유, 무엇을 얼마나 교환했는지, 누가 요청했는지. 세션 상태 메시지는 한 번도 가지 않는다 |

- 서버는 보내기 전에 자기 메시지를 클라이언트와 같은 검증에 통과시킨다(당사자가 아닌 플레이어용 상태는 검증에서 걸려 전송되지 않는다).
- 순서: 한 의도가 일으킨 변화는 (교환이면 인벤토리 메시지 →) 저장 → 세션 상태 → 알림 → 결과 순으로 나간다. 같은 채널이라 요청자는 결과보다 새 상태를 먼저 받는다. 시스템이 스스로 일으킨 변화(시간 초과, 사망, 수면, 거리)는 그 서버 틱의 끝(`server_physics`)에, 접속 종료로 인한 취소는 `on_player_left`에서 바로 나간다.
- 알림과 상태에 거리·시야 제한은 없다.
- 늦게 접속한 클라이언트: 세션은 접속 종료로 취소되므로 다시 접속한 플레이어에게는 세션이 없다(join 조각 없음, 미러 초기화).

저장: 완료된 거래는 세션 상태와 결과를 보내기 전에 월드 전체를 **한 번** 저장한다(줍기·내려놓기와 같은 "주요 트랜잭션"). `InventoryNet`이 교환 트랜잭션으로 세운 "저장 대기"를 `TradeNet`이 `InventoryNetModule.flush_pending_save`로 그 자리에서 내보내므로 틱 끝에 다시 저장하지 않는다. 요청·제안·확정·취소는 저장하지 않는다. 세션은 서버 재시작 뒤에 남지 않는다.

클라이언트 표면(`network.get_module(TradeNetModule.MODULE_NAME) as TradeNetModule`): `request_trade(target_player_id)`, `request_accept(session_id)`, `request_cancel(session_id)`, `request_offer(session_id, item_instance_id, quantity)`, `request_confirm(session_id, revision, confirmed)`(모두 요청 번호를 돌려주고 join 전이면 `NO_REQUEST`. 클라이언트에서 미리 판단하지 않는다), `signal trade_result(request_id, ok, reason)`, `send_raw_*`(테스트 전용), 순수 함수 `validate_trade_request`·`validate_session_request`·`validate_offer_request`·`validate_confirm_request`·`party_state`·`public_notice`. 미러 `client_state`(`ClientTradeState`): `has_session()`, `session()`, `phase()`, `session_id()`, `partner_id()`, `is_requester()`, `revision()`, `my_offer()`, `their_offer()`, `my_confirmed()`, `their_confirmed()`, `last_closed()`, `recent_notices()`(최근 16개), 시그널 `changed`·`session_closed(state)`·`notice_received(notice)`. 미러에는 권한이 없다.

#### 클라이언트 표시(`scripts/presentation/`)

- **키와 뜻**(`TradeIntentPolicy`, 순수 함수): 요청 키(T)는 세션이 없을 때만 "바라보는 상대"(§14.27의 대상 후보 `TreatTargetPolicy`)에게 요청한다. 수락 키(Y)는 상태에 따라 뜻이 다르다: 자기에게 온 요청이면 수락, 열린 세션이면 확정(미러가 보여 주는 `revision`을 실어 보낸다), 이미 확정했으면 확정 취소. 자기가 건 요청에는 아무 일도 하지 않는다. 거절 키(N)는 거절·철회·취소다(서버 의도는 `cancel` 하나). 올리기·내리기 키(O/P)는 **선택 커서(§14.29)가 가리키는 묶음**의 제안 수량을 `trade_offer_step`(1)만큼 늘리거나 줄인다: 미러의 자기 제안 수량에 더하고 0..미러 묶음 수량으로 자른 값을 보내며(`offer_quantity_after`), 바뀌는 것이 없으면 보내지 않는다.
- **HUD 거래 블록**(`build_trade_lines`, 소지품 목록 아래): 세션이 없으면 "거래 요청 [T]: 이름" 또는 "거래 요청 [T]: 상대 없음 (가까이서 바라보기)", 요청 대기 중이면 "거래 요청 중: 이름 | 취소 [N]" 또는 "이름의 거래 요청 | 수락 [Y] 거절 [N]", 열린 세션이면 네 줄("거래 중: 이름", "내 제안 (확정/미확정): …", "상대 제안 (확정/미확정): …", 키 안내).
- **문구**: 거부된 요청은 사용 결과 자리에 문장으로(`format_trade_result`, 승인은 HUD 블록이 바뀌는 것으로 충분해 문구가 없다), 세션이 끝나면 "거래 완료: 이름" 또는 취소 사유 문장(`format_trade_closed`), 자기가 요청하지 않은 세션 안의 변화(교환 실패, 서버가 제안을 고침)는 안내 문장(`format_trade_change`), 다른 두 플레이어의 거래는 이벤트 로그 한 줄 "이름 ↔ 이름 거래"(`format_trade_notice`).
- 키 다섯 개는 `ClientPresentationSettings`에 있고, 설정 검증이 이 Resource의 키 열여섯 개가 서로 다른지, `keys_shared_with`가 이동·줍기 키와 겹치는지 본다(§14.29).

화면 설명은 docs/11 §2.14.

테스트: `tests/unit/item_exchange_test.gd`(묶음 전체 맞바꾸기와 ID 유지·이벤트, 일부 교환의 새 인스턴스와 보존, 합치기와 합쳐져 없어진 ID, 선물과 빈 제안, 꽉 찬 인벤토리끼리의 맞바꾸기, 한쪽이 못 받으면 전무(네 경우)와 불변, 잘못된 제안 사유와 불변, `condition`/`quality`, 고정 seed 300회 교환의 보존·ID·슬롯 불변식, 스냅샷 왕복), `tests/unit/trade_service_test.gd`(설정·조립·저장 문서 없음, 전체 흐름과 한 트랜잭션, 선물, 제안 변경이 양쪽 확정을 푸는 것과 낡은 확정 거부, 누가 누구에게 요청할 수 있는지와 검사 순서·서로 요청, 캐릭터 없는 접속자, 거절·철회·요청 시간 초과(주입된 시계), 세션 취소 사유 일곱 가지와 불변, 의도 직전의 상태 검사, 남의 묶음·수량 초과·상대 제안 건드리기·제3자의 의도·다른 세션 ID·제안 묶음 수 상한, 제안이 인벤토리를 따라감, 자리가 없을 때 세션 유지, 저장 → 재생성 → 로드), `tests/integration/trade_net_test.gd`(서버 1 + 클라이언트 3, 실제 ENet: 전체 흐름에서 두 당사자의 미러와 제3자가 받은 것(상태 0개, 알림 1개의 키 목록, 인벤토리 메시지 0개), 선물 / 거절·철회·시간 초과와 대기 중의 `target_busy` / 거리·수면·무동작·접속 종료·사망으로 인한 취소 / 형식이 틀린 요청 24종·인자를 더 붙인 호출·거짓 요청(남의 묶음, 수량 초과, 상대 제안 빼기, 낡은 revision, 다른 세션 ID, 자기 자신, 제3자의 의도)·클라이언트가 보낸 서버 메시지·끝난 세션에 대한 의도 / join 전 요청과 빈도 초과 / 완료 직후 저장 한 번, 서버 재시작 → 재접속 / RPC 구성·요청 검증·상태와 알림 검증 규칙), `tests/integration/trade_view_test.gd`(실제 클라이언트 세션의 `ClientView`: 실제 입력 액션으로 요청·올리기·내리기·확정·확정 취소·거절·수락·취소, HUD 블록과 결과 문구, 제3자의 이벤트 로그 한 줄), `tests/unit/trade_presentation_test.gd`(키 설정·액션·검증·겹침, 키의 뜻, 올릴 수량, HUD 블록, 결과·종료·변화 문구, 제3자 문구). 고친 기존 테스트: 프로토콜 버전을 단언하는 통합 테스트 일곱(10 → 11).

### 14.31 총기(F-17 1단계, system id `firearms`, 모듈 `FirearmNet`)

사용자 결정(notes/f17-firearms.md): "우클릭 조준 + 좌클릭 발사", "닳음, 발사 300~1000발", NPC "맞힘", "구경별 6종", "가상 이름", "총부터 나눠서". 이번 단계는 총·탄약·장전·발사·복제·임시 화면·루팅이다. 부착물(F-26)은 2026-12-28에 더했다(아래 "부착물"). 활은 없고 수류탄은 §14.32다. 수치와 임시 규칙은 전부 PROVISIONAL(docs/15 §39).

**파일.** `scripts/domain/combat/ranged/`: `FirearmDefinition`(Resource: 모델 하나의 수치와 `kind`·`ammo_item_id`·`slots`), `FirearmCatalog`(`resources/definitions/firearms/` 35개, 아이템·소음·근접 무기 목록과 교차 검증), `FirearmSettings`(`data/tuning/firearm_settings.tres`), `FirearmHitRules`(노드 없는 순수 규칙: 알의 방향, 퍼짐, 경로 위의 대상 찾기), `FirearmService`(ServerSystem). 네트워크는 `scripts/services/multiplayer/`의 `FirearmNetModule`·`ClientFirearmState`·`FirearmNetSettings`(`data/tuning/firearm_net_settings.tres`). 조립: `ServerComposition.create_world`가 `combat` 바로 뒤에 `firearms`를 등록하고 NPC 대상 공급원(`NpcMeleeTargets`)을 붙인다. `install_net_modules`가 `CombatNet` 뒤에 `FirearmNet`을 등록한다. `CompositionConfig`에 `firearm`·`firearms`·`firearm_net`.

**총의 상태는 아이템에 있다.** 총 한 자루는 `max_stack` 1인 아이템이고, 탄창의 탄 수는 `ItemInstance.loaded_rounds`(새 필드), 남은 발사 횟수는 근접 무기처럼 `condition`(남은 횟수/`max_durability`, 반올림)이다. 그래서 총을 내려놓고·줍고·건네고·보관함에 넣고·거래하고·저장해도 탄과 닳음이 총과 함께 간다(`ItemInstance.copy_state_from`·`has_same_state` 한 곳에서 복사·비교한다). `loaded_rounds`는 0이 아닐 때만 사전에 쓰고 없으면 0으로 읽는다. 총이 아닌 아이템의 저장·전송 데이터는 전과 같고 `ItemInstance.SCHEMA_VERSION`은 1 그대로다(docs/15 F17-004). 탄약은 보통 아이템 6종(`ammo_9mm`·`ammo_45`·`ammo_357`·`ammo_556`·`ammo_762`·`ammo_12ga`)이다.

`InventoryService.set_item_firearm_state(inventory_id, item_instance_id, loaded_rounds, condition)`: 총기 규칙만 부르는 변경. 거래 이벤트 `item_state_changed`를 내고 `InventoryNetModule`이 소유자에게 그 아이템을 다시 보낸다(내구도 변화와 같은 경로, 저장 예약 없음). 오류: `unknown_inventory`, `unknown_item`, `item_not_in_inventory`, `bad_condition`, `bad_loaded_rounds`.

**API.**

- `request_fire(world, player_id, aim_yaw, item_instance_id) -> ActionResult`: 한 발. `item_instance_id`는 클라이언트가 고른 총(인벤토리 커서)이고 `""`이면 가장 앞 칸의 총이다.
- `request_reload(world, player_id, item_instance_id) -> ActionResult`: 장전 시작. 탄은 장전이 끝날 때 옮긴다.
- `add_target_source(MeleeTargetSource)`: 좀비 말고 맞을 수 있는 것(NPC). `MeleeTargetSource.apply_ranged_damage(target_id, amount, attacker_id)`가 새로 생겼다.
- `cooldown_remaining(player_id)`, `bloom_of(player_id)`, `is_reloading(player_id)`, `drain_events()`.

발사 검증(순서대로, 먼저 걸린 것 하나. 거부되면 아무것도 바뀌지 않고 난수도 쓰지 않는다):

| 순서 | 사유 코드 | 조건 |
|---|---|---|
| 1 | `combat_unavailable` | 월드·좀비·생존 시스템이 없음 |
| 2 | `bad_aim_yaw` | NaN·무한 또는 `\|aim_yaw\|` > `FirearmSettings.max_abs_aim_yaw` |
| 3 | `unknown_player` / `not_online` / `player_dead` | 플레이어 상태 |
| 4 | `player_resting` / `player_prone` 등 | `ServerWorld.player_attack_block_reason`(근접과 같다) |
| 5 | `no_firearm` | 가진 총이 없음, 또는 이름 댄 아이템이 없거나 내 인벤토리에 없음(남의 총, 바닥의 총) |
| 6 | `not_a_firearm` | 이름 댄 내 아이템이 총이 아님 |
| 7 | `firearm_reloading` | 장전 중. 한 발씩 넣는 총에 탄이 하나라도 들어 있으면 이 요청이 장전을 끝낸다(아래) |
| 8 | `fire_on_cooldown` | 그 플레이어의 마지막 발사에서 `fire_interval_sec`이 지나지 않음(행동 시간 `action_time_sec`, 달력 배속과 무관. `fire_jitter_sec`만큼 이른 요청은 받는다) |
| 9 | `magazine_empty` | `loaded_rounds` < 1 |

부착물을 다는 중이면 발사와 장전이 `firearm_fitting`으로 거부된다.

장전 검증: 위 1·3·4·5·6·7, 그다음 `magazine_full`(탄창이 가득), `no_ammo`(그 총의 탄약이 인벤토리에 없음).

**한 발.** 승인되면 (1) 다음 발사 시각 = 지금 + `fire_interval_sec`. 앞 간격이 끝난 지 `fire_jitter_sec` 0.034초 안이면 그 끝난 때부터 센다(연사 속도가 틱에 맞춰 느려지지 않는다, docs/15 F17-026). 연사 총(`automatic`)도 서버에는 같은 규칙 하나뿐이고, 누르고 있는 동안 간격마다 요청하는 것은 클라이언트다. (2) 이번 발의 퍼짐 = `spread_deg × (1 + 반동 쌓임)`. 그다음 쌓임에 `recoil`을 더하고(`max_bloom` 2.0까지) 쌓임은 초당 `bloom_recovery_per_sec` 1.5씩 줄어든다. (3) 알(`pellets`, 산탄총 8·나머지 1)마다 방향 = 조준 + 퍼짐 × U(−0.5, 0.5). 2D(XZ) 직선이고 높이는 보지 않는다. (4) 그 직선 위에서 사거리 안의 살아 있는 좀비와 공급원의 대상(NPC)을 반지름 `target_radius_m` 0.35m 원으로 보고 가까운 순서로 본다(같은 거리면 ID 순). 사수와 대상 중심 사이가 막혀 있으면(`ServerWorld.is_line_blocked`: 벽·닫힌 문) 건너뛴다. 처음 남는 대상이 맞고, 알은 총의 `pierce`만큼 몸을 더 뚫고 뒤의 대상으로 간다(2026-12-28, docs/15 F17-024). **플레이어는 대상이 아니다**(PvP 꺼짐: 지나간다). 같은 발의 앞 알이 죽인 대상은 뒤 알을 막지 않는다. (5) 피해 = `base_damage × damage_share_at(거리) × pierced_damage_share^뚫은 몸 수 × U(damage_roll_min, damage_roll_max)`(굴림 0.9~1.1, 맞을 때마다). 거리 몫은 `full_damage_m`까지 1이고 사거리 끝의 `far_damage_share`까지 고르게 준다. 좀비는 `apply_damage_to_zombie`, NPC는 `apply_ranged_damage`(열상). (6) 알의 끝점: 맞았으면 대상 원에 들어간 점, 아니면 사거리 끝, 벽에 막히면 이분 탐색 8번(`wall_search_steps`, 사거리/256 정밀도)으로 찾은 벽 앞. 궤적 그림에만 쓴다. (7) 탄 1발과 내구도 1회를 뺀다(맞든 빗나가든). 0회가 되면 총은 부서져 인벤토리에서 사라진다(마지막 발은 나간다). (8) 소음 `noise_loudness`(모델마다, `broadband`)를 사수 자리에 낸다. (9) `StatusService.record_attack`.

**장전.** 넣는 방식은 `FirearmDefinition.loading()`이 종류와 탄창 자리(`slots`의 `magazine`)로 정한다(2026-12-28 고증, 수치는 docs/15 F17-021~023).

| 방식 | 총 | 걸리는 시간(행동 시간) | 탄이 들어가는 때 |
|---|---|---|---|
| `MAGAZINE` | 탄창이 있는 총 | 빈 총은 `reload_sec`, 약실에 탄이 남았으면 그 0.8배(`kept_round_reload_share`: 노리쇠를 만지지 않는다) | 끝날 때 한꺼번에 |
| `ONE_BY_ONE` | 펌프 산탄총, 탄창 자리가 없는 사냥·저격 소총 | 여닫는 몫 `reload_sec × reload_fixed_share` + 넣는 탄 수 × 남은 시간/`magazine_size`. 빈 총을 가득 채우면 `reload_sec` | 여는 몫(절반)이 지난 뒤 한 발씩 |
| `TOGETHER` | 리볼버, 쌍열 산탄총 | `reload_sec` | 끝날 때 한꺼번에 |

**약실의 한 발.** 탄이 남은 채 탄창을 갈면 약실의 탄이 그대로라 `magazine_size` + 1발까지 들어간다(`FirearmDefinition.capacity(loaded)`, HUD는 "탄창 31/30"). 노리쇠가 뒤에서 기다리는 기관단총 셋(`open_bolt`: V9, C45, T9)과 한 발씩 넣는 총, 리볼버, 쌍열은 `magazine_size`까지다.

**장전 멈추기.** 한 발씩 넣는 총에 탄이 하나라도 들어 있을 때 `request_fire`가 오면 장전이 끝난다(`firearm_reload_cancelled`, 사유 `reload_stopped`). 이미 들어간 탄은 남고, 총을 닫는 `reload_stop_sec` 0.4초 뒤부터 쏠 수 있다. 그 요청의 답은 `firearm_reloading`이고 발사는 다음 요청부터다.

탄은 인벤토리의 그 탄약 묶음에서 앞 칸부터 모자란 만큼(있는 만큼) 뺀다(`take_items` 한 번 + `set_item_firearm_state` 한 번). 매 틱 조건을 다시 본다: 접속이 끊기거나 죽거나 눕거나 엎드리면 그 사유로, 총이 인벤토리를 떠나면 `firearm_gone`, 넣는 순간 탄약이 없으면 `no_ammo`로 **취소**되고 탄은 줄지 않는다(한 발씩 넣는 총은 그때까지 넣은 탄이 남는다). 장전 중에는 쏠 수 없다. 여러 명의 장전은 플레이어 ID 순서로 처리한다.

**부착물**(2026-12-28, 사용자 결정 "이대로 진행"). 13종의 아이템이고 정의는 `AttachmentDefinition`(`resources/definitions/attachments/`: 자리 `slot`, 맞는 총 종류 `fits`, 효과 몫, 다는 시간 `fit_sec`)이다. 총에 붙은 것은 `ItemInstance.attachments`(ID 목록, 비었으면 쓰지 않는 필드)에 있어 탄처럼 총과 함께 옮겨지고 저장된다. 효과는 `FirearmCatalog.fitted(firearm_id, attachments)` 한 곳에서 총 정의의 사본에 곱한다. 서버의 규칙, 장전 시간과 탄창 크기, 소음, 클라이언트의 HUD와 퍼짐 표시가 모두 그 사본을 읽는다. 원본 정의는 바뀌지 않는다.

- `request_fit(world, player_id, item_instance_id, firearm_item_id) -> ActionResult`: 이름 댄 아이템이 부착물이면 `firearm_item_id`의 총에(맞지 않거나 ""이면 가진 총 가운데 맞는 첫 총에) 달고, 총이면 마지막에 단 것을 뗀다. 사유: 발사 검증의 1·3·4, `firearm_fitting`, `firearm_reloading`, `no_attachment`(총도 부착물도 아니거나 내 것이 아님), `nothing_fitted`, `no_fitting_gun`, 총 이름이 틀리면 `no_firearm`·`not_a_firearm`. `fit_sec`이 지난 뒤에 옮긴다. 같은 자리에 있던 것은 소지품으로 돌아온다. 확장 탄창을 떼어 넘치는 탄도 돌아온다. 그 사이 눕거나 죽거나 총이나 부착물이 없어지면 취소된다.
- 총이 부서지면 붙어 있던 것은 소지품으로 돌아온다. 총은 `condition` 0으로 남고(gun-repair, 2026-12-31), 탄창의 탄도 확장 탄창을 떼어 넘치는 것만 돌아오고 나머지는 총에 남는다. 부서진 총은 어느 요청에서도 총으로 치지 않는다(`no_firearm`): 쏘기, 장전, 들기, 부착물 달기. 화면도 건너뛴다(`FirearmView._whole`).
- `request_aim(world, player_id, aiming, item_instance_id) -> ActionResult`: 총을 들거나 내린다. 규칙에는 쓰지 않고 남에게 보이는 것만 정한다. 들고 있는 동안 `AIM_REPEAT_SEC` 1초마다 다시 알려서 늦게 온 사람도 1초 안에 본다. 눕거나 죽거나 나가거나 그 총이 없어지면 서버가 내린다.

**이벤트**(JSON-safe, `drain_events`, 최대 `max_pending_events` 256개):

- `firearm_shot`: `attacker_id`, `firearm_id`, `position`[x,y,z], `aim_yaw`, `pellets`(알이 맞힌 몸마다 `{end: [x,z], target_id, damage, target_died}` 한 줄, 가까운 순서. 아무도 멈추지 못한 알은 끝점을 적은 `target_id` "" 한 줄이 더 있다. 모두 16줄까지라 정의 검증이 `pellets × (pierce + 1)`을 본다), `world_time`, 서버 전용 `item_instance_id`·`rounds_left`·`durability_left`·`firearm_broke`.
- `firearm_reload_started`(`duration_sec` = 장전 시간, `rounds` = 넣을 탄 수) / `firearm_reloaded` / `firearm_reload_cancelled`: `attacker_id`, `firearm_id`, `position`, `world_time`, `duration_sec`, 서버 전용 `item_instance_id`·`loaded_rounds`·`reason`.
- 클라이언트에 보내는 소식에는 화면용 필드 둘이 더 있다(2026-12-28, docs/11 §2.27): `emptied`(발사: 마지막 탄이었다, 장전 시작·장전 취소·총을 듦: 탄이 하나도 없다)와 `rounds`(장전 시작). 없어도 되는 필드라 프로토콜 번호는 그대로다. 형식이 틀리면 소식을 버린다.
- `firearm_fit_started`(`duration_sec`, `attachment_id` = 달거나 뗄 것) / `firearm_fitted` / `firearm_fit_cancelled`, `firearm_aimed` / `firearm_lowered`: 장전 이벤트와 같은 필드. 총기 이벤트에는 모두 그 총의 `attachments`가 붙는다(비었으면 없음).

**저장.** 월드 문서 `systems.firearms` = `{schema_version: 1, rng_seed, rng_state}`(64비트 값은 문자열). 같은 시드와 같은 요청이면 같은 결과이고, 저장 → 다시 만들기 → 불러오기 뒤에도 난수가 이어진다. 발사 간격·반동 쌓임·진행 중인 장전은 저장하지 않는다(다시 시작하면 0, 진행 중이던 장전은 없던 일이 되고 탄은 그대로). 손상된 문서(버전 불일치, 숫자가 아닌 시드·상태)는 거부하고 상태를 바꾸지 않는다. 총의 탄·내구도는 아이템과 함께 인벤토리·셀 문서에 저장된다.

**프로토콜 변경 있음: `BuildInfo.PROTOCOL_VERSION` 27 → 28.** 새 모듈과 RPC 5개, join 스냅샷의 `modules.FirearmNet` 조각(`last_sequence`), 본인 인벤토리 행의 `loaded_rounds`.

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_fire(request_id: int, aim_yaw: float, item_instance_id: String)` | 0 reliable | 아래 표 |
| C→S | `_rpc_request_reload(request_id: int, item_instance_id: String)` | 0 reliable | 아래 표 |
| S→요청자 | `_rpc_fire_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 서버 발신만, 타입, `request_id` ≥ 0, `reason` ≤ 64자, `ok`일 때만 빈 사유 |
| S→요청자 | `_rpc_reload_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 위와 같다 |
| S→클라이언트 | `_rpc_firearm_events(events: Array[Dictionary])` | 0 reliable | 서버 발신만, 배열·항목 수 ≤ 64, 항목마다 `ClientFirearmState.validate_event`와 순번 증가 |

**프로토콜 변경 있음: 40 → 41**(2026-12-28, 부착물). RPC 3개, 이벤트 종류 5개와 필드 `attachments`·`attachment_id`, 인벤토리와 바닥 아이템 행의 `attachments`.

| 방향 | RPC | 채널/모드 | 받는 쪽 검증 |
|---|---|---|---|
| C→S | `_rpc_request_fit(request_id: int, item_instance_id: String, firearm_item_id: String)` | 0 reliable | 장전 요청과 같다. 한도도 장전과 함께 센다 |
| C→S | `_rpc_request_aim(request_id: int, aiming: bool, item_instance_id: String)` | 0 reliable | `aiming`이 bool. 한도는 발사와 함께 센다. 답은 없다 |
| S→요청자 | `_rpc_fit_result(request_id: int, ok: bool, reason: String)` | 0 reliable | 장전 결과와 같다 |

요청에는 플레이어·위치·대상·피해 인자가 없다. 사수는 보낸 peer의 플레이어이고, 인자 수가 고정이라 남의 ID를 끼워 넣은 호출은 핸들러에 닿지 않는다. 남의 총 ID를 대면 `no_firearm`이다.

| 순서 | 사유 코드 | 조건 | 요청자에게 결과 |
|---|---|---|---|
| 1 | `not_joined` | join을 마치지 않은 peer | 보내지 않음 |
| 2 | `bad_type` | `request_id`가 int가 아님, `aim_yaw`가 float가 아님, `item_instance_id`가 String이 아님 | `request_id`가 0 이상 int일 때만 |
| 3 | `bad_sequence` | `request_id` < 0 | 보내지 않음 |
| 4 | `bad_aim_yaw` | 발사만. NaN·무한·범위 밖 | 보냄 |
| 5 | `bad_item_id` | 아이템 ID가 64자 초과 | 보냄 |
| 6 | `rate_limited` | peer별 토큰 버킷. 발사 24/s·버스트 24, 장전 4/s·버스트 4(따로 센다). 형식이 틀린 요청은 토큰을 쓰지 않는다 | 보냄 |
| 7 | `combat_unavailable` | 총기 시스템이 없음 | 보냄 |
| 8 | `FirearmService`의 사유 | 위 규칙. 정상 플레이에서 흔하므로 횟수만 센다 | 보냄 |

발사 한도 24/s의 근거: 가장 빠른 총의 간격이 0.05초(초당 20발)이므로 그보다 조금 넉넉하게 잡았다. 한도를 넘는 요청은 어차피 `fire_on_cooldown`이다(docs/15 F17-007).

결과는 요청자에게만 간다. 장전 요청의 승인은 "시작했다"는 뜻이고 끝은 이벤트로 안다. 결과는 그 요청이 만든 이벤트보다 먼저 간다.

공개 이벤트(모든 수신자가 같은 값을 받는다. 서버 전용 필드는 `to_public_event`의 목록에 없어 보내지지 않는다):

| 필드 | 타입/범위 | 내용 |
|---|---|---|
| `sequence` | int ≥ 1 | 서버 세션 순번(저장하지 않음) |
| `event_type` | `firearm_shot` / `firearm_reload_started` / `firearm_reloaded` / `firearm_reload_cancelled` | 다른 값은 버린다 |
| `attacker_id`, `firearm_id` | String 1~64자 | 사수, 총 모델 |
| `position` | Vector3(유한) | 사수의 서버 위치 |
| `world_time` | float ≥ 0 | 월드 시계 |
| `aim_yaw` | float, `\|값\|` ≤ π | 발사만 |
| `pellets` | Array 1~16개 | 발사만. 알마다 `end: Vector2`(x,z), `target_id: String`(빗나가면 ""), `target_died: bool`, `damage: float ≥ 0`(`FirearmNetSettings.broadcast_damage_numbers`가 꺼지면 없음). 아무도 안 맞은 알이 죽였다고 하면 버린다 |
| `duration_sec` | float ≥ 0 | 장전 이벤트만 |

받는 사람(`_is_for`): 사수 본인, 사수가 서 있는 셀을 보고 있는 peer, 발사라면 맞은 좀비·NPC를 알고 있는 peer. 본인이 아직 모르는 좀비를 맞혔으면 그 좀비를 먼저 알려 준다(`ZombieNetModule.ensure_known`). 내용은 수신자마다 같아서, 모르는 대상의 ID가 다른 알에 들어 있을 수 있다(docs/15 F17-015). 늦게 접속한 클라이언트에게 지난 이벤트를 다시 보내지 않는다.

**화면**(임시 모양, docs/11 키 표). `ClientPresentationSettings.aim_mouse_button`(오른쪽)을 누르고 있는 동안 조준이다(건축 모드에서는 꺼짐). 조준 중 공격 버튼(왼쪽)은 발사, 눕기 키(R)는 장전이고, 조준하지 않을 때는 둘 다 전과 같다(근접 공격, 눕기). 서서 조준한 채 시점을 돌리면 이동 의도(방향 0, 새 yaw)를 0.05초에 한 번까지 보낸다(`MoveIntentSender.TURN_INTERVAL_SEC`). 전에는 움직일 때만 yaw가 가서 몸과 총이 따라 돌지 않았다. 옷 입는 키(`[`)는 소지품 커서가 부착물이나 총을 가리키면 `request_fit`을 보낸다. 연사 총은 누르고 있으면 `FirearmView.wants_shot`이 간격마다 한 번 요청한다. 장전 중에는 한 발씩 넣는 총을 새로 당길 때만 요청한다(장전을 멈춘다). 인벤토리 커서가 총을 가리키면 그 아이템 ID를, 아니면 ""을 보낸다(`FirearmView.request_item_id`). `FirearmView`(Node3D)가 조준선과 퍼짐의 양쪽 끝 선, 발사마다 총구 섬광(0.05초, 빛과 함께 조준 방향으로 뻗는 불꽃 그림 두 장을 엇갈려 세운다)과 알마다 궤적 선(0.1초)을 그리고, 사수 손에 총을 0.8초 보인다(로컬 플레이어는 조준하는 동안 계속). 총 모델은 `StyleAActor.show_firearm`이 `items/<총 ID>.glb`(원점 = 손잡이, 총구 −Z, 위 +Y)를 오른손 본에 붙이고, 없으면 상자다. 총이 보이는 동안 사수는 총을 겨누는 자세를 하고, 섬광과 선은 그 총의 총구에서 시작한다(docs/11 §2.25). 소지품 HUD 아래에 "총 이름 · 탄창 12/15 · 예비 30"(예비 = 그 탄약의 인벤토리 합계)과 장전 중 표시가 붙는다. 퍼짐 표시는 본인의 발사 이벤트로 서버 규칙을 따라 계산한 추정이다(서버의 쌓임은 복제하지 않는다). 거부 사유는 공격 결과 자리에 문장으로 나오고, 간격·장전 중 거부는 문구가 없다.

**루팅.** 하위 표 `firearms_civilian`(권총·리볼버·사냥 소총·펌프·쌍열 22정), `firearms_military`(기관단총·저격·돌격 13정), `firearms_police`(권총 3·기관단총 2·펌프 2), `ammo_civilian`, `ammo_military`, `ammo_police`. 총의 가중치는 희귀도에서 나온다(`MeleeWeaponDefinition.RARITY_LOOT_WEIGHTS`, 근접 F-3과 같은 값). `gen_gun_store`·`gen_police`·`gen_armory`에 하위 표 줄만 더했다(docs/15 F17-013). 부착물은 `attachments_civilian`·`attachments_police`·`attachments_military`에서 나온다(F17-028).

테스트: `tests/unit/firearm_definition_test.gd`(ID 표 계약, 종류별 범위, 정의 규칙, 조립, 희귀도 가중치), `firearm_hit_rules_test.gd`, `firearm_service_test.gd`(사유 하나하나, 탄·내구도, 간격, 연사, 반동, 장전·여러 묶음·취소, 벽, 플레이어 통과, NPC, 산탄 8알, 같은 시드, 저장→불러오기, 손상 문서), `firearm_item_state_test.gd`(`loaded_rounds`가 내려놓기·줍기·건네기·보관함·거래·셀 문서·월드 저장을 거쳐 남는지), `firearm_view_test.gd`(총 고르기, HUD 줄, 요청 간격, 섬광·궤적·손의 총, 조준 버튼 설정), `tests/integration/firearm_net_test.gd`(실제 ENet 서버 + 클라이언트 2: 장전→발사, 결과와 이벤트, 조작된 인자, 접속 전 요청, 한도, 위조 서버 RPC, 사칭 불가, 늦은 접속, 잘못된 서버 메시지), `firearm_attachment_test.gd`(부착물의 계약과 효과, 달고 떼기, 취소, 부서진 총), 화면은 `attachment_pose_test.gd`·`gun_sounds_test.gd`(docs/11 §2.29~2.31).

### 14.32 수류탄(grenade, system id `grenades`, 모듈 `GrenadeNet`)

사용자 결정(2026-12-28, `notes/grenade.md`): "좀비, NPC, 던진 사람은 다치고 다른 플레이어는 다치지 않습니다.", "벽 뒤는 안전하고 건물은 부서지지 않습니다.", "총보다 소리가 크고, 경찰서와 무기고에서 아주 드물게 나옵니다." 수치는 전부 PROVISIONAL(docs/15 §55).

**파일.** `scripts/domain/combat/throwable/`: `GrenadeSettings`(`data/tuning/grenade_settings.tres`, 규칙과 요청 빈도), `GrenadeService`(ServerSystem). 네트워크는 `scripts/services/multiplayer/grenade_net_module.gd`, 화면은 `scripts/presentation/grenade_view.gd`(docs/11 §2.26). `ServerComposition`이 `firearms` 바로 뒤에 `grenades`를, `FirearmNet` 뒤에 `GrenadeNet`을 등록하고 NPC 대상 공급원(`NpcMeleeTargets`)을 붙인다. 행동할 수 있는지(`FirearmService.player_block_reason`)와 날아가다 벽에 막히는 곳(`FirearmService.free_path_end`)은 총과 같은 함수다.

**던지기.** 요청은 의도만 담는다: 방향, 바라는 거리, 어느 수류탄. 검증 순서(첫 실패가 이김, 실패하면 아무것도 바뀌지 않음): `grenade_unavailable`, `bad_aim_yaw`, `bad_throw_distance`(NaN·무한·음수), 총과 같은 사람 상태(`unknown_player`·`not_online`·`player_dead`·쉬는 중·엎드림), `no_grenade`(가진 수류탄이 아님), `throw_on_cooldown`. 받아들이면 하나를 쓰고, 거리는 3~20m 안으로 맞춘다. 총알을 막는 것이 길에 있으면 그 바로 앞에 떨어진다. 떨어지는 자리는 던진 순간 정해진다.

**폭발.** 던지고 3초(행동 시간) 뒤, 던진 사람이 나갔거나 죽었어도 터진다. 6m 안에 있고 `ServerWorld.is_line_blocked`에 가리지 않은 좀비, NPC, 던진 사람이 다친다. 피해는 가운데 180에서 가장자리 20까지 거리에 비례해 줄고 난수는 없다. NPC와 던진 사람에게는 열상 하나가 생긴다. 다른 플레이어는 대상 목록에 없다. 구조물은 그대로다. 소음(크기 100, 가장 큰 총이 80)은 터진 자리에서 나므로 좀비는 던진 사람이 아니라 그 자리로 간다.

**이벤트.** `grenade_thrown`·`grenade_exploded` `{event_type, attacker_id, position, landing, fuse_sec, world_time}`. 공개형은 `world_time`을 뺀 다섯 칸이고 위치는 Vector3다. 던진 사람과, 던진 자리나 떨어진 자리의 셀을 아는 사람에게 간다. 누가 얼마나 다쳤는지는 넣지 않는다(좀비·NPC·부상 복제가 이미 알린다). 나중에 들어온 사람은 타는 중인 수류탄을 모르고 폭발만 받는다.

**프로토콜 변경 있음: `BuildInfo.PROTOCOL_VERSION` 39 → 40.** RPC 3개(채널 0, 신뢰성 순서): `_rpc_request_throw(request_id, aim_yaw, distance_m, item_instance_id)`, `_rpc_throw_result(request_id, ok, reason)`(요청자만), `_rpc_grenade_event(event)`. 요청은 피어마다 초당 4번(`rate_limited`).

**저장.** 아이템은 인벤토리와 함께 저장된다. 타는 중인 수류탄은 저장하지 않는다: 던지고 3초 안에 서버가 꺼지면 터지지 않고 없어진다(docs/15 GR-06).

**루팅.** `grenade`(한 칸 3개)를 `gen_police`(가중치 0.1)와 `gen_armory`(0.3)에만 넣었다.

테스트: `tests/unit/grenade_service_test.gd`, `grenade_view_test.gd`, `tests/integration/grenade_net_test.gd`(서버 1 + 클라이언트 2).

### 14.33 제작, 요리, 무기 수리, 총·탄 제작과 분해, 작업대(F-8·F-10·F-18·F-12, system id `crafting`, 모듈 `CraftingNet`)

사용자 결정(2026-12-31, `notes/f8-crafting.md`): 제작 창은 마우스로 고르고, 스튜·볶음밥·잼에는 냄비가 필요하고, 첫 요리법은 일곱 가지다("추천대로 하자"). 설계(`notes/f8-crafting-design-2026-12-31.md`)는 "그대로". 같은 날 "요리 모델 냄비 말고도 후라이팬등 여러가지"와 "추천대오"(`notes/f8-cookware.md`)로 도구 넷과 요리법 셋이 늘었다: 볶음밥은 프라이팬, 끓인 라면은 양은 냄비, 고기 채소 구이는 석쇠, 끓인 물 셋은 주전자, 스튜와 잼은 냄비를 쓴다. 수치는 전부 PROVISIONAL(docs/15 §56).

**파일.** `scripts/domain/crafting/`: `RecipeDefinition`(`resources/definitions/recipes/*.tres`: 결과와 개수, 재료와 개수, 도구 후보, 불이 필요한지, 시간, 기술과 경험치, 닳은 정도를 물려주는 재료), `RecipeCatalog`(아이템 정의에 없는 이름이 있으면 서버가 시작하지 않는다. 기술 이름이나 수가 잘못된 요리법은 오류로 적고 빼고 시작한다), `CraftingRules`(무엇이 모자란지, 어느 묶음을 쓰는지. 순수 함수라 서버와 제작 창이 같은 답을 낸다), `CraftingService`(ServerSystem). 네트워크는 `crafting_net_module.gd`와 거울 `client_crafting_state.gd`, 화면은 docs/11 §2.32.

**시작**(`try_start`). 요청에는 요리법 이름만 있다. 어느 불과 어느 묶음을 쓰는지는 서버가 정한다. 검증 순서(첫 실패가 이김, 실패하면 아무것도 바뀌지 않음): `not_online`, `player_dead`, `player_resting`, `player_prone`, `unknown_recipe`, `already_crafting`, `busy`(건축·굽기, 보관함, 거래, 장전·부착물, 휘두르기·쏘기·던지기의 쿨다운), `fire_out`(작업 거리 안에 타는 모닥불이 없음), `tool_missing`, `materials_missing`.

**진행.** 틱마다 `행동 시간 × handling_multiplier × WORK_SPEED`만큼 나아간다(건축과 같은 식). 다음이면 멈추고 재료는 그대로 남는다. 다시 하면 처음부터다: 위의 사람 상태, `moved`(시작한 자리에서 0.5m), `interrupted`(맞음), `stopped`(스스로), `switched`(다른 일을 시작함. 그 일은 막지 않는다), `fire_out`, `tool_missing`, `materials_missing`. 다른 일은 `CraftingService`가 각 시스템에 물어서 안다. 그 시스템들은 제작을 모른다. 그래서 가장 나중에 등록한다.

**완성.** 결과를 아무도 못 보는 분리 인벤토리에서 만들어 `InventoryService.exchange_items` 한 번으로 재료와 맞바꾼다. 재료가 비운 칸을 결과가 쓸 수 있다. 그래도 칸이 없으면 발밑에 놓는다. 방망이로 만든 무기는 그 방망이의 닳은 정도를 이어받고, 여럿이면 가장 덜 닳은 것을 쓴다. 경험치는 완성한 사람이 받는다(`SkillService.record_crafted`). 굽기도 하나에 요리 2점을 준다.

**인원.** 만드는 사람은 불의 작업 인원(`max_workers_per_structure`)에 들지 않는다. 한 불에서 여럿이 만들 수 있다.

**프로토콜 변경 있음: `BuildInfo.PROTOCOL_VERSION` 41 → 42.** RPC 4개(채널 0, 신뢰성 순서): `_rpc_request_start(request_id, recipe_id)`, `_rpc_request_stop(request_id)`, `_rpc_result(request_id, ok, reason)`(요청자만), `_rpc_rows(rows)`(접속한 모두). 행은 `{player_id, recipe_id, fire_id, done, left_sec, reason}`(프로토콜 47부터 `fire_id` 대신 `place_id`)이고 `recipe_id`가 `""`이면 끝났다는 뜻이다. 자세처럼 모두에게 간다. 불은 번호만 가므로 그 불을 모르는 클라이언트는 자리를 알 수 없다. 진행은 매 틱 보내지 않는다: 클라이언트가 `left_sec`으로 막대를 그리고, 속도가 0.05 넘게 바뀔 때만 다시 알린다. 접속 조각에는 지금 만드는 사람이 있다. 검사 순서: `not_joined`, `bad_type`, `bad_sequence`, `rate_limited`(초당 5번), 그다음 규칙.

**저장.** 형식은 바뀌지 않았다. 만들던 것은 저장하지 않는다: 서버가 꺼지거나 접속이 끊기면 재료가 남고 처음부터 한다.

**다른 시스템의 일(F-7, 2027-01-02).** `start_work(world, player_id, recipe, place_id, finish)`는 요리법 목록에 없는 일을 같은 규칙으로 시킨다(시작 검사, 속도, 멈추는 까닭, 모두에게 가는 행). 끝나면 만든 것을 주는 대신 `finish`를 부르고, 그것이 돌려준 까닭으로 끝난다. 지금은 텃밭의 심기와 거두기가 쓴다(§15.5.2). 클라이언트가 이름으로 시작할 수 있는 것은 여전히 요리법뿐이다.

**밀가루와 빵(F-7, 2027-01-02).** 요리법 둘이 늘었다: 밀가루(밀 2, 도구와 불 없음)와 빵(밀가루 2, 끓인 물 1, 냄비, 불). `CraftingRules.KIND_OF`에 생수가 끓인 물의 한 종류로 들어가서 빵에는 어느 쪽이나 된다. 생수를 이름으로 쓰는 스튜와 끓인 라면은 그대로다.

**프로토콜 42 → 43**(f8-cookware): 메시지는 그대로다. 새 아이템과 요리법을 모르고 볶음밥에 냄비를 보여 줄 이전 클라이언트를 막는다.

**아이템과 루팅.** 새 아이템 12개(스튜, 볶음밥, 잼, 샐러드, 끓인 라면, 고기 채소 구이, 철사, 도구 다섯: 냄비, 프라이팬, 양은 냄비, 주전자, 석쇠). 도구는 집·가게·대형마트, 더러운 물은 창고와 집, 철사는 자재 창고·공장·창고에 넣었다. 생고기와 달걀은 집에서 더 자주 나오고 대형마트에도 나온다(docs/15 CR-05).

**무기 수리(F-10, 2026-12-31).** 사용자 결정(`notes/f10-repair-design-2026-12-31.md`): 부서진 무기를 남겨 고칠 수 있게 하기 "그렇게 해", 새 재료 고철 "그래". 총은 그다음에 더했다("고칠 수 있게 하고"). 새 시스템 없이 제작에 "고치는 일"을 더했다.

- **부서진 물건.** `ItemInstance.is_broken()`은 `condition`이 0이라는 뜻이다. `CombatService`는 마지막으로 맞힌 뒤 무기를 없애지 않고 0으로 둔다. 부서진 것은 무기 고르기, `CraftingRules.carried_of`(도구와 재료의 수)와 `materials_of`, NPC가 자기 물건을 세는 곳(`NpcSurvivalSense.items_of`), 무장했는지 보는 곳(`NpcSocial`)에서 빠진다. NPC의 무기는 전처럼 사라진다(`NpcFighting`).
- **요리법.** `RecipeDefinition.repairs`(고칠 수 있는 물건들)가 있으면 수리이고 결과 물건은 없다. 넷이다: `repair_wood`, `repair_metal`, `repair_machine`, `repair_gun`(총 35정). `RecipeCatalog.all()`은 만드는 것만 주고, 물건의 수리는 `repair_of(item_id)`로 찾는다.
- **시작.** 요청에 고칠 물건의 인스턴스 ID가 더 있다. 물건 없는 수리와 물건을 붙인 제작은 `unknown_recipe`다. 그다음은 `item_missing`(가지고 있지 않거나 이 방법으로 고치는 물건이 아님), `not_worn`(닳지 않음), 그리고 제작과 같은 도구와 재료 검사다. 고치는 물건 자신은 도구로 세지 않는다. 재료는 시작할 때의 수리 레벨로 줄인다(`SkillService.reduced_costs`).
- **진행과 완성.** 시간, 속도, 멈추는 까닭은 제작과 같다. 고치던 물건이 손을 떠나도 `item_missing`으로 멈춘다. 끝나면 재료를 없애고 `condition`에 `CraftingRules.REPAIR_SHARE`(0.5)를 더한다(1까지).
- **프로토콜 43 → 44.** `_rpc_request_start(request_id, recipe_id, item_id)`에 셋째 값이 생겼다("" = 만들기). 행에는 고치는 물건이 없다: 다른 사람에게는 요리법만 보인다.
- **프로토콜 44 → 45**(gun-repair): 메시지는 그대로다. 부서진 총을 멀쩡한 총으로 아는 이전 클라이언트를 막는다.
- **저장.** 형식은 그대로다. 부서진 물건은 `condition` 0으로 저장된다.
- **모르는 채로 보이는 곳.** 보관함, 바닥, 거래의 행에는 `condition`이 없다(전부터). 부서진 무기도 거기서는 이름만 보인다(docs/15 WR-08).
- **고철**(`scrap_metal`, 10개씩 쌓임)은 자재 창고, 공장, 창고의 루팅 표에 있다(docs/15 WR-05).

**총과 탄 만들기, 총 분해(F-18, 2026-12-31).** 사용자 결정(`notes/f18-gun-crafting.md`): 만들 수 있는 총은 "모두", 분해는 "넣자", 총 수리 재료는 "그대로". 새 시스템도 새 메시지도 없다.

- **요리법 43개.** 탄 7가지(망치), 총 35정(렌치), 분해 하나(`dismantle_gun`, 렌치). 재료 수는 docs/15 GC-01~GC-03. `RecipeDefinition.group`이 있으면 제작 창의 "총·탄약"에 그 이름의 제목 아래로 들어간다. 만든 총은 새것이고 비어 있다.
- **분해.** `RecipeDefinition.dismantles`(분해할 수 있는 물건들)가 있으면 재료 대신 고른 물건 하나를 없앤다. 수리처럼 요청에 인스턴스 ID가 있어야 한다(`needs_item()`). 거부 순서도 수리와 같고 `not_worn`만 없다: 새것도 부서진 것도 분해된다. 분해 중에 그 총이 손을 떠나면 `item_missing`, 쏘거나 장전하면 `switched`로 멈춘다.
- **돌아오는 것.** 총 부품 2개, 총에 남은 탄, 붙어 있던 부착물. 무엇이 들어 있는지는 `FirearmService.contents_of`가, 돌려주는 것은 `ServerWorld.give_items`가 한다(F-7에서 `FirearmService.give_back`을 옮겼다. 수확물도 이 함수로 준다). 칸이 없으면 발밑에 놓인다.
- **늘어나지 않는다.** 가장 싼 총도 부품 4개가 들고 분해하면 2개다(`crafting_rules_test.gd`가 35정 모두 확인한다).
- **프로토콜 45 → 46.** 메시지는 그대로다. 새 아이템과 요리법을 모르는 이전 클라이언트를 막는다.
- **루팅.** 새 아이템 셋(`gunpowder` 10개씩, `bullet_casings` 50개씩, `firearm_parts` 10개씩 쌓임)을 총포상, 무기고, 경찰서에, 화약과 총 부품은 공장에도 넣었다. "없음"과 하위 표의 가중치를 함께 바꿔 총과 탄이 나오는 양은 전과 같다(계산, docs/15 GC-04).

**작업대(F-12 가운데 작업대만, 2026-12-31).** 사용자 결정(`notes/f12-workbench.md`): 총 만들기만 작업대가 필요하고 작업대와 보관 상자를 깐 바닥에도 놓는다("추천대로").

- **요리법.** `RecipeDefinition.needs_bench`가 총 35정에만 켜져 있다. `needs_fire`와 함께 켤 수 없다. 탄, 분해, 수리에는 없다.
- **시작과 멈춤.** `BuildingService.nearest_workbench(position)`이 작업 거리(`work_range_m` 2.5m) 안에서 가장 가까운 서 있는 작업대를 준다. 없으면 도구와 재료보다 먼저 `bench_missing`으로 거부한다. 만드는 동안 그 작업대가 철거되면 `bench_missing`으로 멈추고 재료는 남는다. 다른 작업대로 옮겨 가지 않는다. 한 작업대에서 여럿이 만들 수 있다.
- **곳.** `Work.fire_id`가 `place_id`(불이나 작업대, "" = 아무 데서나)가 되었고 행에서도 이름이 바뀌었다. 클라이언트는 이것으로 어느 작업대 앞에 선 자세인지 그린다. 제작 창은 `BuildPresentation.is_workbench_near()`로 같은 거리를 안내한다(정하는 것은 서버다).
- **프로토콜 46 → 47.** 행의 칸 이름, 구조물 이름 `workbench`, 한 타일의 바닥과 가구가 이전 클라이언트에 없다. 저장 형식은 그대로다: 자리는 저장하지 않고 정의의 `placement`에서 다시 구한다. 이전에 지은 보관 상자도 그 자리에 그대로 있다.

테스트: `tests/unit/crafting_rules_test.gd`(자료, 모자란 것, 쓰는 묶음, 수리, 총·탄의 재료, 분해), `crafting_service_test.gd`(시작·멈춤·완성, 재료 수 보존, 가득 찬 가방, 닳은 방망이, 경험치, 수리의 거부와 재료 감소, 분해에서 돌아오는 것, 총과 작업대), `client_crafting_state_test.gd`(거울의 행 검사와 막대), `tests/integration/crafting_net_test.gd`(실제 ENet 서버 + 클라이언트 2, 수리와 분해 포함), 부서진 무기는 `combat_melee_variety_test.gd`·`combat_durability_net_test.gd`·`npc_scavenge_test.gd`·`npc_social_test.gd`, 화면은 `crafting_window_test.gd`·`crafting_view_test.gd`·`campfire_cook_pose_test.gd`, 모델은 `crafting_item_models_test.gd`.

## 15. Phase 3 구현 현황

Phase 3(docs/13 §5, §15) 티켓의 계약을 티켓마다 한 절씩 적는다. 결정 기록은 docs/00, 임시 수치와 확인하지 못한 것은 docs/15 §15.

### 15.1 월드 셀 격자와 셀 생명주기(P3-1, docs/00 ADR-023, system id `world_cells`)

서버 쪽 기반이다. 클라이언트별 복제 범위(P3-2), 건물·보관함(P3-3), 구조물(P3-4~)은 이 절의 seam을 쓴다. `PROTOCOL_VERSION`은 바꾸지 않았다(새 RPC·새 메시지 형식이 없다).

**순수 도메인(`scripts/domain/world_cells/`, 노드 없음)**

| 구성 요소 | 계약 |
|---|---|
| `WorldCellSettings` (`data/tuning/world_cell_settings.tres`) | `cell_size_m`(50), `bounds_min_m`·`bounds_max_m`(x·z, ±250 = 500m × 500m), `active_radius_cells`(2), `preload_radius_cells`(3, 활성 반경보다 커야 한다), `preload_lookahead_sec`(4), `deactivate_delay_sec`(5), `unload_delay_sec`(20), `refresh_period_sec`(0.25), `max_preload_loads_per_refresh`(4), `retry_delay_sec`(5). `validate()`, `validate_play_area(world_half_extent_m)`(플레이 영역이 경계 안에 있어야 한다. `CompositionConfig.validate`가 부른다). 시간은 모두 행동 시간(실제 초) |
| `WorldCellGrid` | `cell_of(position) -> Vector2i`(높이 무시, 음수는 내림, 경계 위·밖은 가장자리 셀, 유한하지 않은 좌표는 0으로 본다), `cell_id_at(position)`, `id_of(cell)`/`parse_id(id)`(`cell_<cx>_<cz>`, 정확히 그 형식만), `is_valid_cell_id`, `contains_cell`, `contains_position`, `cell_min_corner`/`cell_center`, `cells_within(center, radius)`(체비쇼프 거리의 정사각형, 맵 안만, x·z 순), `ring`, `neighbours`, `distance`, `cell_count`, `min_cell`/`max_cell`, `signature()`(셀 크기와 경계: 저장이 어떤 격자로 나뉘었는지) |
| `WorldCellLifecycle` | 상태 `UNLOADED, LOADING, PRELOADED, ACTIVE, SAVING, UNLOADING`. 허용 전이: `UNLOADED→LOADING`, `LOADING→PRELOADED`(성공)·`UNLOADED`(실패), `PRELOADED⇄ACTIVE`, `PRELOADED→SAVING`, `SAVING→UNLOADING`(성공)·`PRELOADED`(실패), `UNLOADING→UNLOADED`. `can_transition`, `is_loaded`(PRELOADED·ACTIVE·SAVING), `is_simulated`(ACTIVE만) |
| `WorldCellIndex` | 메모리에 있는 월드 엔티티가 어느 셀에 있는지. `put(entity_id, kind, cell_id) -> 이전 셀`(이동 포함), `remove`, `remove_kind`, `cell_of`, `kind_of`, `entities_in_cell(cell_id, kind = "")`(정렬), `count_in_cell`, `occupied_cell_ids`. 종류는 지금 `item`(월드 아이템)과 `zombie` |
| `WorldCellDocument` | 셀 저장 문서의 틀: `{schema_version: 1, cell_id, world_items, systems}`. `create`, `is_empty`, `validate` |

**`ServerWorld`가 가진 것과 시스템이 묻는 창구**: `cell_grid`, `cell_index`(월드마다 하나), `cell_id_at(position)`, `cell_coords_at(position)`·`cell_id_of(cell)`(매 틱 경계 통과를 확인하는 쪽이 문자열을 만들지 않게), `is_cell_simulated(cell_id)`·`is_simulated_at(position)`(ACTIVE인가), `is_cell_loaded(cell_id)`(메모리에 있는가), `saves_cell_document(cell_id)`(지금 저장하면 그 셀의 엔티티가 셀 문서로 가는가), `cell_document(cell_id)`, `restore_cell_document(cell_id, document)`, `release_cell(cell_id)`, `notify_cell_active(cell_id, active)`, `repartition_from(cell_documents)`. 시스템은 셀 계산을 직접 하지 않고 이 함수들만 쓴다. 셀 서비스가 없는 월드(직접 만든 `ServerWorld`)는 모든 셀이 시뮬레이션되고 메모리에 있는 것으로 답하므로 P3-1 전과 같이 동작한다.

**`ServerSystem` 훅 다섯(기본은 아무것도 하지 않음)**: `on_cell_activated(world, cell_id)`, `on_cell_deactivated(world, cell_id)`, `to_cell_document(cell_id) -> Dictionary`(없으면 `{}`, `schema_version` 포함), `restore_cell_document(world, cell_id, document) -> 오류`(먼저 전부 검증하고 오류가 있으면 아무것도 바꾸지 않는다), `release_cell(world, cell_id)`(ID는 `EntityRegistry.release`로 내려놓는다: tombstone 아님). 셀에 엔티티를 두는 시스템은 `cell_index`를 갱신하고 이 다섯을 구현한다. 지금 구현한 것은 `ZombieService`이고 월드 아이템은 `InventoryService`의 `cell_snapshot`/`restore_cell_snapshot`/`release_cell`/`world_item_ids_in_cell`/`reassign_world_item_cells`를 `ServerWorld`가 같은 자리에서 부른다. `EntityRegistry.release(id)`가 새로 생겼다.

**`WorldCellService`(`scripts/services/world/world_cell_service.gd`)**: `ServerComposition`이 **가장 먼저** 등록한다(같은 틱의 다른 시스템이 이번 틱의 셀 상태를 보고, 플레이어가 월드에 들어올 때 다른 시스템보다 먼저 셀을 로딩한다).

- 입력은 `ServerWorld.online_player_ids()`와 그 플레이어들의 서버 위치뿐이다. 클라이언트가 보낸 값은 쓰지 않는다. 접속만 하고 캐릭터가 없는 플레이어, 오프라인 플레이어는 셀을 깨우지 않는다.
- 살펴보기(`refresh`): `refresh_period_sec`마다, 그리고 플레이어가 월드에 들어오거나 새 캐릭터를 시작할 때 즉시. 플레이어 셀에서 활성 반경 안은 ACTIVE, 사전 로딩 반경 안과 미리보기 위치 주변은 메모리에 둔다. 플레이어에게 지금 필요한 셀(활성 영역과 그 바깥 한 줄)은 그 자리에서 로딩하고, 그 밖의 원하는 셀(더 바깥 줄, 미리보기 위치 주변)은 한 번에 `max_preload_loads_per_refresh`개씩 가까운 것부터 로딩한다. 기본값(활성 2, 사전 로딩 3)에서는 필요한 셀이 사전 로딩 영역 전체다.
- 히스테리시스: 원하지 않게 된 ACTIVE 셀은 `deactivate_delay_sec` 뒤에 PRELOADED가 되고, 원하지 않게 된 PRELOADED 셀은 `unload_delay_sec` 뒤에 해제된다. 그 사이에 다시 원하게 되면 기다림은 취소된다. ACTIVE 셀과 맞닿은 셀은 해제하지 않는다.
- 해제는 `WorldCellStore.request_save_cells`의 완료가 성공한 뒤에만 한다(SAVING → UNLOADING). 전용 서버에서는 비동기 완료까지 SAVING으로 메모리에 남는다. 실패하면 PRELOADED로 돌아가고 `retry_delay_sec` 뒤에 다시 시도한다. 저장소가 없으면 해제하지 않는다. 엔티티도 저장 문서도 없는 셀만 내릴 때는 저장소를 부르지 않는다.
- 로딩 실패: 그 셀은 UNLOADED로 남고(활성화되지 않는다) 셀 ID와 사유를 오류 로그에 남기며 `retry_delay_sec` 뒤에 다시 시도한다. 다른 셀과 플레이어는 영향을 받지 않는다.
- 떠돌이: 로딩되지 않은 셀에 메모리 엔티티가 있으면(P3-1 전 저장, 새 월드의 시드, 플레이어에게서 먼 스폰) 다음 살펴보기와 모든 저장 직전에 그 셀을 로딩해(저장돼 있던 내용과 합쳐서) 정상 상태로 만든다.
- 월드 시계가 멈춰 있으면(접속자 0명) 아무 셀도 바뀌지 않는다.
- 시그널: `cell_state_changed(cell_id, from, to)`, `cell_loaded(cell_id)`, `cell_unloading(cell_id)`(저장은 끝났고 엔티티는 아직 읽을 수 있다), `cell_unloaded(cell_id)`. 조회: `state_of`, `is_loaded`, `is_simulated`, `loaded_cell_ids`, `active_cell_ids`. 도구·테스트: `load_all_saved_cells(world)`. 진단: `load_count`, `unload_count`, `failed_load_count`, `failed_save_count`, `refresh_count`.

**`WorldCellStore`(해제한 셀을 두는 곳)**: `load_cell(cell_id) -> {error, document}`(문서가 비어 있으면 "저장된 것이 없는 셀"), 동기 `save_cells(world, cell_ids) -> Error`, 완료 콜백을 받는 `request_save_cells(world, cell_ids, completed)`, `saved_cell_ids()`, `document_of`, `saves_loaded_cells()`. 기본 클래스는 메모리에 문서를 두는 구현(테스트·도구용, 즉시 완료)이고, 전용 서버의 `SaveWorldCellStore`는 `WorldPersistence.request_save`로 백그라운드 저장한다. `WorldPersistence.load_or_create`가 붙인다. `ServerComposition.create_world`만으로 만든 월드에는 저장소가 없어 셀을 해제하지 않는다(시뮬레이션 정지만 한다).

**시뮬레이션 정지(좀비)**: `ZombieService`는 ACTIVE 셀의 좀비만 "깨어 있는" 목록에 두고, 틱마다 그 목록만 이동·AI 판단(시야·청각·공격)·시체 제거를 처리한다(`simulated_count()`). 다른 셀의 좀비는 상태·타이머·RNG까지 그대로 멈춘다.

- 활성 셀에서 사전 로딩 셀로 걸어 들어간 좀비는 경계를 넘은 틱에 색인이 새 셀로 바뀌고 멈춘다. 그 셀이 활성화되면 하던 일을 이어 간다. 메모리에 없는 셀로는 들어가지 못한다(그 걸음을 되돌린다, `blocked_move_count`).
- 소음은 깨어 있는 좀비만 듣는다. 깨어나는 좀비는 그 전에 난 소음을 듣지 못한다(아직 남아 있는 소음이어도). 즉 비활성 셀까지 닿은 소음은 거기서 버려진다. 기본 수치에서는 가장 큰 소음이 들리는 거리(99m)가 항상 시뮬레이션되는 거리(100m)보다 짧다.
- 멈춘 좀비도 서버 규칙으로 피해를 받을 수 있고, 깨어날 때 공격자를 알아챈다.
- 지나간 시각(행동 시각 기준의 탐색 종료, 시체 제거 시각)은 깨어난 뒤 첫 처리에서 한꺼번에 적용된다.
- 플레이어는 셀과 함께 내려가지 않는다. 플레이어 이동의 맵 경계 제한은 예전부터 있던 `GameplaySettings.world_half_extent_m` clamp 그대로다(새 코드 없음).

**저장 배치**(docs/10 §3·§4·§6): `cells/<cell_id>.json`(WorldCellDocument, docs/14 §3), world_state.json 스키마 4, world_state `systems.world_cells = {schema_version: 1, grid: WorldCellGrid.signature()}`.

- 엔티티는 셀 문서와 월드 문서 중 한 곳에만 있다. 저장된 월드(`SaveWorldCellStore`)에서는 메모리에 있는 셀의 엔티티가 전부 그 셀 문서로 가고, world_state에는 로딩되지 못한 셀의 떠돌이만 남는다(보통 없음). 메모리 저장소·저장소 없음에서는 메모리에 있는 엔티티가 world_state에 남는다(P3-1 전과 같은 모양). `ServerWorld.to_documents()`는 `{world_state, players, cells, replace_cells}`를 돌려주고 `restore_documents(world_state, players, cells = {})`의 `cells`는 메모리 저장소로 만든 문서에만 쓴다.
- `SaveService.save_world(world_id, world_state, players, cells = {}, replace_cells = false)`, `load_cell(world_id, cell_id) -> {error, document, warnings}`, `saved_cell_ids(world_id)`, `load_world`의 결과에 `cell_ids`. 엔티티가 없는 셀 문서는 파일을 만들지 않고 있던 파일을 없앤다.
- 셀 해제 = `WorldPersistence.request_save(world)` = 한 세대 전체 저장 요청. 해당 세대의 성공 완료 뒤 해제한다. 서버 시작은 셀을 하나도 메모리에 올리지 않는다.
- 셀을 로딩할 때 저장본보다 메모리가 우선이다: 이미 메모리에 있는 ID(주운 아이템 등)와 은퇴한 ID(다 쓴 아이템, 치운 시체)는 건너뛰고 경고를 남긴다. 그래서 셀 파일이 오래된 백업에서 복구돼도 아이템이 둘이 되거나 되살아나지 않는다.
- 격자가 바뀐 저장(`systems.world_cells.grid`가 지금 설정과 다름): `WorldPersistence`가 셀 파일을 전부 읽어 `ServerWorld.repartition_from`으로 메모리에 올리고 위치로 셀을 다시 정한 뒤, 셀 파일 전체를 한 세대에 바꿔 쓴다. 읽지 못하는 셀 파일이 있으면 시작을 거부하고 저장은 그대로 둔다.

**클라이언트 복제**(새 RPC 없음): 서버 메모리에 있는 셀(ACTIVE와 PRELOADED)의 월드 아이템·좀비가 접속자 전원에게 간다.

- 월드 아이템: 새 모듈 `WorldCellNetModule`(`WorldCellNet`, 자체 RPC 없음)이 `cell_loaded`에서 그 셀의 아이템을 기존 `InventoryNet._rpc_world_items_added`로, `cell_unloading`에서 아이템마다 기존 `NetworkService._rpc_world_item_removed`로 보낸다. 두 파일을 고치지 않으려고(하나는 동결, 하나는 다른 티켓 소유) 메시지를 이름으로 부른다.
- 좀비: `ZombieNetModule`이 같은 두 시그널에서 그 셀의 좀비마다 기존 `zombie_spawned`/`zombie_removed` 전선 이벤트를 번호가 이어지는 이벤트 흐름에 넣는다. 월드에서 실제로 생기거나 없어진 것이 아니므로 `ZombieService`의 도메인 이벤트와 `server_events_drained`에는 들어가지 않는다. 이렇게 나타난 좀비는 다음 스냅샷(0.1초 이내)이 올 때까지 미러에서 idle·체력 100%로 보인다.
- 나중에 접속한 클라이언트의 join 스냅샷에는 그 순간 메모리에 있는 것만 들어간다.

**아이템 이동(P2-T15·T16, §14.29·§14.30)과 셀**: 세 규칙이 지켜진다. 새 RPC·새 저장 형식은 없다.

- 내려놓기: 묶음 전체든 일부든, 월드에 놓이는 인스턴스는 놓인 위치의 셀 ID를 `location_id`로 갖고 셀 색인에 들어간다(`InventoryService._move_to_world`). 일부 내려놓기로 생기는 새 ID의 인스턴스도 같다. 그래서 그 셀이 해제될 때 셀 문서로 저장되고, 다시 로딩될 때 같은 ID·수량·위치로 돌아온다.
- 줍기: 주운 인스턴스는 합쳐지든 아니든 셀 색인에서 빠진다. 일부만 합쳐진 것은 ID를 지닌 채 인벤토리에 있고(들고 있는 아이템은 셀과 함께 내려가지 않는다), **전부 합쳐져 없어진 것은 ID가 은퇴(tombstone)한다**. 셀을 로딩할 때 메모리에 있는 ID와 은퇴한 ID는 건너뛰므로, 그 셀의 저장본이 나머지 저장보다 오래됐어도(백업에서 복구) 합쳐진 수량이 다시 생기지 않는다. 일부만 합쳐진 것의 옛 수량도 되살아나지 않는다(메모리의 수량이 우선).
- 거래(`exchange_items`)와 `transfer_item`은 들고 있는 아이템만 다룬다: 셀 색인을 건드리지 않고, 없어진 묶음의 ID는 은퇴한다. `TradeService`는 셀에 두는 엔티티가 없어 셀 훅을 구현하지 않고, 두 플레이어의 서버 위치 사이 거리만 본다.
- 한계: 셀 파일이 백업에서 복구되면 그 백업 뒤에 그 셀에 내려놓은 것은 사라진다(묶음 전체든 일부든 같다). 복제는 되지 않지만 수량은 줄 수 있다(docs/15 §14.6 "확인하지 못한 것").

**테스트**: `tests/unit/world_cell_grid_test.gd`(좌표·ID·음수·정확한 경계·이웃·전이 표·색인), `world_cell_service_test.gd`(서버 위치 기반 활성화, 전이 순서, 히스테리시스, 미리보기, 로딩 예산, 로딩 실패·저장 실패, 저장소 없음, 떠돌이, 해제→재로딩 동일성), `world_cell_gating_test.gd`(비활성 셀의 좀비는 이동·감지·공격하지 않고 같은 조건의 활성 셀 좀비는 한다, 소음, 경계, 처리량), `world_cell_save_test.gd`(셀 파일, v3→v4, 빈 셀, 백업, 바뀌지 않은 파일), `world_cell_measure_test.gd`(측정값 출력), `tests/integration/world_cell_persistence_test.gd`(저장→재시작→복구, 구버전 저장, 시드 아이템 재생성 없음, 해제 세대의 일관성, 격자 변경, 손상된 셀 파일), `world_cell_net_test.gd`(두 클라이언트 미러의 제거·추가·일치). 아이템 이동과 셀: `tests/unit/item_moves_in_cells_test.gd`(일부 내려놓기의 셀·색인·셀 문서, 합쳐진 줍기의 색인 제거와 ID 은퇴, 일부 내려놓기·합쳐진 줍기 뒤 해제→재로딩의 수량 보존과 ID 유일, 줍기 전의 셀 문서가 돌아와도 합쳐진 수량이 되살아나지 않음, 내려놓기·합쳐진 줍기·완료된 거래 뒤 해제된 셀이 있는 월드 문서 왕복), `tests/integration/item_moves_cell_persistence_test.gd`(같은 흐름의 저장→재시작→복구를 실제 파일로 두 번, 디스크의 world_state와 셀 파일 전체에서 수량 보존·ID 유일·은퇴 ID 없음, 줍기 전 백업 셀 파일로 복구된 재시작).

**P3-2가 알아야 할 것**: (1) 클라이언트별 범위는 `WorldCellNetModule`과 `ZombieNetModule`의 `cell_loaded`/`cell_unloading` 처리와 `NetworkService._build_join_snapshot`·`ZombieNetModule.build_join_fragment`·좀비 스냅샷 전송 세 곳을 "그 접속자의 관심 셀"로 거르면 된다. 관심 셀 계산에는 `WorldCellGrid.cells_within`과 `ServerWorld.cell_index.entities_in_cell`을 쓸 수 있다. (2) 지금은 PRELOADED 셀의 엔티티도 전송된다. (3) 아이템 제거는 아이템마다 메시지 하나다. (4) `InventoryNetModule`과 `NetworkService`에 공개 함수를 두면 이름으로 RPC를 부르는 부분을 없앨 수 있다. (5) 직접 `inventory.spawn_world_item`을 부르는 서버 코드는 여전히 복제되지 않는다(docs/15 P2-119). (6) 클라이언트 쪽 바닥·경계 표시는 서버의 `WorldCellSettings.bounds`와 `world_half_extent_m`이 같은 사각형임을 전제로 하면 된다.

### 15.2 셀 기반 복제 범위와 클라이언트 테스트 맵(P3-2)

접속자마다 **자기 플레이어 주변 셀**의 월드 아이템과 좀비만 받는다. 이 절이 §14.12·§14.13·§14.17·§14.29·§15.1의 "접속 중인 모든 클라이언트에게 보낸다", "거리 필터가 없다"는 서술보다 우선한다(플레이어 자신에 관한 것은 예외: 아래 "플레이어는 전역"). 클라이언트는 서버가 알려 준 맵 배치로 500m × 500m 테스트 맵의 바닥·가장자리·셀 경계를 그린다. 임시 수치·결정·측정값은 docs/15 §15.2(P3-031~P3-055).

**프로토콜 변경 있음**: `BuildInfo.PROTOCOL_VERSION` 12 → 13(12는 먼저 병합된 P3-4a 구조물 메시지다, §15.4). 새 RPC 하나, 새 전선 이벤트 둘, 새 접속 조각 둘, 그리고 기존 메시지 몇 개의 뜻이 바뀌었다(아래 "메시지"). 기존 RPC의 서명은 바뀌지 않았다.

#### 관심 셀 기능(재사용 가능, 아이템·좀비를 모른다)

| 구성 요소 | 파일 | 계약 |
|---|---|---|
| `InterestSettings` | `scripts/services/multiplayer/interest_settings.gd`, `data/tuning/interest_settings.tres` | `interest_radius_cells`(2): 플레이어가 있는 셀에서 이만큼 안의 셀(정사각형, 체비쇼프 거리)이 관심 셀이 된다. `keep_margin_cells`(1): 한번 관심 셀이 된 셀은 `반경 + 여유`칸(`keep_radius_cells()` = 3)보다 멀어져야 빠진다. `validate()`, `validate_against(world_cells)`: `반경 + 여유 ≤ WorldCellSettings.preload_radius_cells`(서버가 그 플레이어 주변에 메모리로 두는 범위를 넘지 못한다). `CompositionConfig.interest`, `CompositionConfig.validate()`가 둘 다 부른다 |
| `CellInterest` | `scripts/services/multiplayer/cell_interest.gd` | 노드 없는 순수 장부. 접속자(peer)별 관심 셀 집합. 아래 표 |
| `InterestNetModule` | `scripts/services/multiplayer/interest_net_module.gd` | NetModule `InterestNet`, **RPC 없음**, 서버에서만 동작. `CellInterest`를 만들어 `NetworkService.cell_interest`에 걸고 서버 위치로 갱신한다. `ServerComposition.install_net_modules`가 **가장 먼저** 등록한다 |

`CellInterest` API(`network.cell_interest`, 서버 전용. 클라이언트와 모듈 없는 조립에서는 null):

| API | 계약 |
|---|---|
| `signal cell_gained(peer_id, cell_id)` | 그 접속자에게 그 셀에 지금 있는 것을 전부 알려라 |
| `signal cell_lost(peer_id, cell_id)` | 그 접속자에게서 그 셀의 것을 전부 치워라(엔티티는 아직 읽을 수 있다) |
| `is_interested(peer_id, cell_id) -> bool`, `peers_for_cell(cell_id) -> PackedInt32Array`(정렬) | 엔티티가 생기거나 바뀌거나 없어질 때 누구에게 보낼지 |
| `cells_of(peer_id) -> PackedStringArray`(x, z 순), `cell_count_of`, `has_peer`, `peer_ids` | 조회 |
| `begin_peer(peer_id, in_world, position)` | 접속하는 peer의 첫 셀을 **시그널 없이** 정한다: 그 셀의 내용은 접속 스냅샷으로 간다 |
| `update_peer(peer_id, in_world, position)` | 다시 살펴보고 바뀐 만큼 `cell_lost`(먼저) → `cell_gained`를 낸다. 셀이 그대로면 아무 일도 하지 않는다 |
| `remove_peer(peer_id)` | 나간 peer를 잊는다(시그널 없음) |
| `notify_cell_loaded(cell_id)` / `notify_cell_unloading(cell_id)` | 셀이 서버 메모리에 들어옴 / 나가려 함 |
| `update_count`, `recompute_count`, `gained_count`, `lost_count` | 진단값 |

규칙:

- 입력은 **서버가 가진 플레이어 위치**뿐이다. 클라이언트가 보낸 값은 쓰지 않는다.
- 영역은 플레이어 **위치**가 아니라 플레이어가 있는 **셀** 기준의 정사각형이고 맵 밖 셀은 없다(`WorldCellGrid.cells_within`). 음수 좌표는 격자와 같이 내림한다.
- **히스테리시스는 공간 여유뿐이다(시계 없음)**: 관심 셀은 `interest_radius_cells` 안에 들어와야 생기고 `keep_radius_cells()` 밖으로 나가야 없어진다. 여유가 1칸 이상이면 한 경계를 왔다 갔다 해도 첫 통과 뒤로는 아무것도 바뀌지 않는다. 그래서 같은 자리에 서 있어도 **걸어온 길에 따라** 바깥 고리 한 줄이 다를 수 있다(접속한 사람은 정사각형만, 걸어온 사람은 지나온 쪽 한 줄을 더 갖는다).
- **월드에 캐릭터가 없는 접속자**(P2-T9: 접속했지만 캐릭터를 만들기 전)는 관심 셀이 없다. 캐릭터가 월드에 들어오는 순간(`on_player_joined`) 한꺼번에 얻는다. **죽은 캐릭터**는 월드에 있으므로(`ServerWorld.is_online`) 몸이 있는 자리 주변을 계속 본다(셀 생명주기와 같은 기준, docs/15 P3-029).
- **서버 메모리에 없는 셀은 누구의 관심 셀도 아니다**: "peer P가 셀 C에 관심 있다" = "P는 지금 C의 내용을 받고 있다". 셀이 메모리에 들어오면 그 셀을 원하는 peer가 얻고(`cell_gained`), 나가려 하면 가진 peer가 잃는다(`cell_lost`). 그래서 §15.1의 `cell_loaded`/`cell_unloading`을 각 모듈이 따로 들을 필요가 없다. 셀 서비스가 없는 월드는 모든 셀이 메모리에 있는 것으로 본다.
- 갱신: `InterestNetModule.server_physics`가 **매 서버 틱** 모든 접속자를 살핀다(다른 모듈보다 먼저). 플레이어가 월드에 들어올 때는 그 자리에서. 서버 코드가 위치를 직접 옮기면 다음 틱에 반영된다.

#### `network_service.gd`의 변경(동결 이후 세 번째, 이 티켓에서 바꾼 전부)

1. `var cell_interest: CellInterest = null`(공개. `InterestNetModule`이 서버 시작 때 넣는다).
2. 공개 함수 둘: `is_cell_of_interest(peer_id, cell_id) -> bool`, `peers_interested_in(cell_id) -> PackedInt32Array`. `cell_interest`가 null이면 각각 `true`, `joined_peers()`(= P3-2 전의 동작).
3. `_build_join_snapshot`: 모듈 조각을 **먼저** 만들고(관심 모듈의 조각이 그 접속자의 셀을 정한다) `world_items`에는 `is_cell_of_interest(peer, cell_index.cell_of(item))`인 것만 넣는다. 스냅샷의 형식과 키는 그대로다.
4. `_rpc_request_pickup`: 성공했을 때 `_rpc_world_item_removed`를 모든 접속자가 아니라 `peers_interested_in(result.event.from_cell_id)`에게 보낸다. 거부했을 때 요청자에게 보내는 사유를 `_public_pickup_reason`으로 거른다(아래 "클라이언트를 믿지 않는다").
5. 새 private 함수 `_public_pickup_reason(peer_id, item_id, reason)`.

RPC 서명·채널·순서·저장 시점은 바뀌지 않았다. 플레이어에 관한 것(`_rpc_player_joined`/`_rpc_player_left`/`_rpc_position_snapshot`, 스냅샷의 `players`)은 건드리지 않았다.

#### 무엇을 누가 받는가

| 서버에서 일어난 일 | 보내는 곳 | 받는 접속자 |
|---|---|---|
| 접속(join) | `NetworkService` 스냅샷 `world_items`, `ZombieNet` 조각 `rows` | 그 접속자의 관심 셀에 있는 것만 |
| 접속자가 셀을 얻음(걸어감, 월드 진입, 셀이 메모리에 들어옴) | `WorldCellNetModule` → `InventoryNetModule.send_world_items_added(peer, entries)` / `ZombieNetModule`의 조정(아래) | 그 접속자 |
| 접속자가 셀을 잃음(걸어 나감, 셀이 메모리에서 나감) | `WorldCellNetModule` → `InventoryNetModule.send_world_items_removed(peer, ids)` / `ZombieNetModule`의 조정 | 그 접속자 |
| 아이템을 내려놓음(묶음 전체·일부, 사망 시 전부 내려놓기) | `InventoryNetModule._rpc_world_items_added` | 놓인 셀(이벤트의 `cell_id`)에 관심 있는 접속자. 소지품 변화는 그대로 소유자에게만 |
| 아이템을 주움(합쳐진 경우 포함) | `NetworkService._rpc_world_item_removed` | 놓여 있던 셀(`from_cell_id`)에 관심 있는 접속자. 결과와 소지품 변화는 그대로 요청자에게만 |
| 좀비 생성(`zombie_spawned`) | `ZombieNetModule._rpc_zombie_events` | 그 좀비의 셀에 관심 있는 접속자(그때부터 그 좀비를 "안다") |
| 그 밖의 좀비 이벤트(감지, 상태 변화, 공격, 피해, 사망, 제거) | 같음 | 그 좀비를 아는 접속자. `zombie_attacked`의 비공개 필드는 그대로 맞은 플레이어에게만 |
| 좀비 위치 스냅샷 | `ZombieNetModule._rpc_zombie_snapshot` | 접속자마다 자기가 아는 좀비의 행만 |
| 근접 공격 이벤트(`melee_attack`) | `CombatNetModule._rpc_combat_events` | 공격자 본인(항상), 맞은 좀비를 아는 접속자, 빗나간 공격은 공격자의 셀에 관심 있는 접속자 |
| 플레이어에 관한 것(위치, 생존 공개 이벤트, 자세, 캐릭터 행, 거래·치료 알림) | 기존 그대로 | **모든 접속자**(이 티켓에서 범위를 두지 않았다) |
| 구조물(§15.4: 접속 조각, 배치·철거·문, 셀 로딩·해제) | `StructureNetModule` 그대로 | **모든 접속자**, 서버 메모리에 있는 모든 셀(아직 범위를 두지 않았다, docs/15 P3-056). P3-5 브랜치에서 해소: 그 셀에 관심 있는 접속자, 셀 얻음/잃음 때 추가/제거(§15.5 "복제 범위") |

요청자에게 가는 결과(`_rpc_pickup_result`, `_rpc_drop_result`, `_rpc_melee_result` 등)와 소유자 전용 메시지는 관심 셀과 무관하게 항상 간다. 요청자의 미러는 다음 불변식으로 일관된다: **미러에 있는 월드 아이템·좀비 = 지금 관심 셀에 있는 것**. 내려놓은 아이템의 셀이 (아주 드물게) 아직 요청자의 관심 셀이 아니면 추가는 가지 않고, 다음 틱에 그 셀을 얻을 때 함께 간다.

#### 메시지

| 방향 | RPC / 조각 | 채널/모드 | 내용 |
|---|---|---|---|
| S→C | `InventoryNet._rpc_world_items_removed(item_instance_ids: Array[String])` **(새 RPC)** | 0 reliable | 더는 관심 없는 셀의 월드 아이템을 미러에서 뺀다. 한 메시지에 `max_items_per_message`(32, 상한 64)개까지. 미러에 없는 ID는 조용히 건너뛴다(방금 누가 주웠을 수 있다). 아이템은 월드에 그대로 있다 |
| S→C | `InventoryNet._rpc_world_items_added(items)` (기존) | 0 reliable | 형식 그대로. 받는 사람만 달라졌다 |
| S→C | `NetworkService._rpc_world_item_removed(item_instance_id)` (기존) | 0 reliable | 형식 그대로. 줍기로 없어진 아이템 하나. 받는 사람만 달라졌다 |
| S→C | `ZombieNet._rpc_zombie_events(tick, first_sequence, events)` (기존 RPC) | 0 reliable | **순번이 클라이언트별**이다: 그 클라이언트에게 보낸 이벤트만 1부터 센다(구멍 없음). 새 전선 이벤트 둘이 실린다(아래) |
| S→C | `ZombieNet._rpc_zombie_snapshot(tick, rows)` (기존 RPC) | 2 unreliable_ordered | 형식 그대로. 그 클라이언트가 아는 좀비의 행만 |
| S→C | `CombatNet._rpc_combat_events(events)` (기존 RPC) | 0 reliable | 형식 그대로. 순번은 서버 전체의 것이라 멀리 있는 클라이언트에게는 **구멍**이 보인다(뒤로 가지는 않는다) |
| S→C | 접속 조각 `modules.WorldCellNet` = `{cell_size_m: float, bounds_min_m: [x, z], bounds_max_m: [x, z]}` **(새 조각)** | 0 reliable(`_rpc_join_accepted` 안) | 서버의 `WorldCellGrid.signature()`. 캐릭터가 없는 접속자에게도 간다 |
| S→C | 접속 조각 `modules.InterestNet` = `{}` **(새 조각, 비어 있음)** | 같음 | 만드는 과정에서 그 접속자의 첫 관심 셀이 정해진다 |
| S→C | 접속 조각 `modules.ZombieNet` (기존) | 같음 | `rows`는 관심 셀의 좀비만, `event_sequence`는 그 클라이언트 자신의 흐름이 시작하는 번호(새 접속자는 0) |

새 전선 이벤트(`ZombieNetProtocol`, `ZombieService`는 만들지 않는다):

| 이벤트 | 필드(`event_type`, `zombie_id`, `world_time` 공통) | 뜻 |
|---|---|---|
| `zombie_entered` | `position: [x, y, z]`, `yaw`, `state`(`ZombieState.STATE_NAMES`), `health_fraction`(0~1) | 그 좀비가 이 클라이언트의 관심 셀에 들어왔다. 스냅샷 행과 같은 내용이라 **있는 그대로**(상태·체력·시체 여부) 나타난다. docs/15 P3-015("로딩된 좀비가 잠깐 idle·체력 100%로 보인다")는 해소됐다 |
| `zombie_left` | 없음 | 그 좀비가 관심 셀에서 나갔다. 좀비는 월드에 그대로 있다 |

클라이언트 미러(`ClientZombieState`)는 `zombie_entered`를 "추가 또는 최신으로 교체"(이미 있으면 `zombie_added`를 다시 내지 않는다), `zombie_left`를 `zombie_removed`와 같이 처리한다. 표시 계층은 "생김/치워짐"(`zombie_spawned`/`zombie_removed`)과 "시야에 들어옴/나감"을 이벤트 종류로 구분할 수 있다.

#### 좀비: 접속자별 흐름과 조정

`ZombieNetModule`은 접속자마다 흐름 하나(`PeerStream`: 아는 좀비 집합, 자기 순번, 보낼 이벤트)를 둔다. 흐름은 그 접속자의 접속 조각을 만들 때 시작하고 나가면 없어진다.

- **조정(reconcile)**: 스냅샷을 보내는 틱마다(기본 10Hz) 메모리의 모든 좀비를 각 접속자의 관심 셀과 대조한다. 알아야 하는데 모르는 좀비는 `zombie_entered`, 알고 있는데 관심 셀에 없는(또는 메모리에서 나간) 좀비는 `zombie_left`를 그 접속자의 흐름에 넣는다. 좀비가 관심 영역 경계를 걸어서 넘는 것, 접속자가 걷는 것, 월드 진입, 셀의 로딩·해제가 모두 이 한 번의 대조로 처리된다. 그래서 **나타나고 사라지는 시점은 최대 스냅샷 한 주기(0.1초) 늦을 수 있다**. 한 틱 안의 순서는 이벤트 수집 → 조정 → 이벤트 전송 → 스냅샷 전송이라, 나타난 좀비는 같은 틱의 스냅샷 행보다 먼저 미러에 있다.
- 조정 사이에 난 이벤트는 "아는 접속자"에게만 가므로, 아직 `zombie_entered`를 받지 않은 접속자는 그 이벤트를 받지 않는다. 상태와 체력은 `zombie_entered`가 최신 값으로 전한다.
- 유령·중복이 없다: 미러의 구성원은 reliable 이벤트(`zombie_spawned`/`zombie_entered`/`zombie_removed`/`zombie_left`)로만 바뀌고, 늦게 온 스냅샷은 없는 좀비를 만들지 않는다.
- `server_events_drained`는 그대로 모든 도메인 이벤트를 낸다(누가 받았는지와 무관). 조정이 만든 두 이벤트는 들어 있지 않다.
- 서버 공개 함수(다른 모듈용): `knows_zombie(peer_id, zombie_id) -> bool`, `ensure_known(peer_id, zombie_id) -> bool`(모르는 좀비면 `zombie_entered`를 그 자리에서 보낸 뒤 true. 좀비가 없거나 흐름이 없으면 false).
- `build_join_fragment`는 접속당 한 번 불린다는 전제로 흐름을 시작한다. 이미 흐름이 있는 peer에 대해 부르면(도구·테스트) 흐름을 건드리지 않고 "지금 접속하면 받을 것"만 돌려준다.

#### 좀비에 딸린 다른 것들(각 결정은 docs/15 §15.2)

- **전투 이벤트**(`CombatNetModule._is_for`): 공격자 본인은 항상 받는다(자기 행동의 결과). 명중한 공격은 맞은 좀비를 아는 접속자에게, 빗나간 공격(좀비를 지목하지 않음)은 공격자가 서 있는 셀에 관심 있는 접속자에게 간다. 공격자가 맞힌 좀비를 모르는 경우(근접 사거리에서는 설정이 맞으면 일어나지 않는다)에는 먼저 `ensure_known`으로 알려 준다. 그래서 "모르는 좀비에 관한 이벤트"는 누구에게도 가지 않는다.
- **좀비의 공격**(`zombie_attacked`): 맞은 플레이어는 그 좀비를 모르더라도 이벤트를 받는다(자기 감염 판정이 들어 있다). 이때도 먼저 `zombie_entered`로 알려 주고(`forced_known_count`), 그 좀비가 관심 셀 밖이면 다음 조정에서 `zombie_left`로 다시 빠진다. 본인의 상처·감염은 이와 별개로 `SurvivalNet`의 본인 이벤트·스냅샷으로 항상 간다.
- **소음**: 소음은 클라이언트에 복제되지 않는다(P2-A1부터). 소음에 반응한 `zombie_detected`(감각 종류, 소음 위치)는 그 좀비를 아는 접속자에게만 간다.
- **생존 공개 이벤트**(`player_wounded` 등): 플레이어에 관한 것이라 모든 접속자에게 간다(어느 좀비가 물었는지는 들어 있지 않다).

#### 플레이어는 전역(임시, docs/15 P3-041)

플레이어 행·위치 스냅샷·플레이어에 딸린 공개 사실(생존 공개 이벤트, 자세 행, 캐릭터 행, 거래 완료·치료 알림)은 이 티켓에서 범위를 두지 않았다. 위치 스냅샷과 접속·퇴장 알림은 동결된 `network_service.gd`가 보내고, 플레이어를 키로 쓰는 미러가 다섯 모듈에 있어(`SurvivalNet`, `PostureNet`, `CharacterNet`, `TradeNet`, `InventoryNet`의 알림) 범위를 두려면 "플레이어가 시야에 들어옴/나감"을 그 전부에 넣어야 한다. 별도 티켓으로 둔다.

#### 클라이언트를 믿지 않는다

줍기 판정은 그대로 서버의 사거리 검사뿐이다: 관심 셀 밖의 아이템 ID를 보내도 서버 위치에서 사거리 안이면 줍고, 아니면 거부한다. 달라진 것은 **거부 사유를 알려 주는 방식**이다(`NetworkService._public_pickup_reason`, ADR-009):

| 서버 내부 사유 | 요청자에게 가는 사유 |
|---|---|
| `unknown_item`(없는 ID) | `item_not_in_world` |
| `item_not_in_world`(누가 들고 있음) | `item_not_in_world` |
| `too_far`·`inventory_full`, 그 아이템의 셀이 요청자의 관심 셀이 **아님** | `item_not_in_world` |
| `too_far`·`inventory_full`, 관심 셀임(미러에 있는 아이템) | 그대로 |
| 요청자 자신에 관한 사유(`player_dead`, `player_resting`, `not_online`), 형식·빈도 사유 | 그대로 |

즉 자기가 받지 않은 아이템에 대해서는 "없는 ID", "남이 들고 있는 것", "먼 곳에 놓인 것"을 구별할 수 없다. 거부 카운터(`rejected_intent_count`)와 로그에는 서버 내부 사유가 남는다. 내려놓기·소비·거래의 사유 가리기(`InventoryNetModule.public_reason` 등)는 그대로다.

#### P3-030 정리(이름으로 부르던 RPC)

`WorldCellNetModule`은 더 이상 다른 노드의 RPC를 메서드 이름으로 부르지 않는다. `InventoryNetModule`에 서버 공개 함수 둘이 생겼다: `send_world_items_added(peer_id, entries) -> int`, `send_world_items_removed(peer_id, item_instance_ids) -> int`(보낸 개수. 형식이 맞지 않는 항목은 오류 로그 후 뺀다. 메시지 분할 포함). `NetworkService._rpc_world_item_removed`는 줍기 전용으로 남았고 `WorldCellNetModule`은 쓰지 않는다. `WorldCellNetModule`은 `cell_interest`의 `cell_gained`/`cell_lost`만 듣는다(§15.1의 `cell_loaded`/`cell_unloading`을 직접 듣지 않는다). 생성자 인자(`InventoryNetSettings`)는 없어졌다.

#### 클라이언트 맵(`scripts/presentation/`, `scenes/main/client_view.tscn`)

- **맵 배치는 서버에서 온다**: `ClientWorldMap`(`scripts/services/multiplayer/client_world_map.gd`, `WorldCellNetModule.client_map`)이 접속 조각을 검증해(유한값, 크기 > 0, 최대 > 최소, 한 축의 셀 수 ≤ 100000, 키 정확히 셋) 보관하고, 같은 값으로 `WorldCellGrid`를 만들어 서버와 **같은 셀 계산**을 쓴다(`cell_id_at`). 클라이언트는 자기 `world_cell_settings.tres`를 읽지 않는다(테스트: 서버가 25m·20m 셀의 다른 맵을 돌려도 클라이언트가 그 맵을 그린다). 검증에 실패하면 맵은 "모름" 상태이고 아무것도 그리지 않는다.
- **순수 계산** `WorldMapPresentation`: `ground(bounds_min, bounds_max)`(중심과 크기), `edge_boxes(...)`(가장자리 벽 넷: 안쪽 면이 맵 경계, 맵 **바깥**에 선다), `overlay_cells`, `cell_border_segments(...)`(플레이어 셀 주변 셀들의 경계선, 한 번씩, 맵 경계에서 자름), `cell_labels(...)`(셀마다 ID와 위치). HUD 문구는 `ClientPresentationFormatter.build_map_lines(cell_id, position, overlay_visible, settings)`.
- **노드** `WorldMapVisuals`(`%WorldMap` 아래): `Ground`(PlaneMesh, 맵 크기), `Edges`(벽 넷), `CellOverlay`(`Borders`: 선 메시, `Labels`: 셀 ID 라벨). 배치가 바뀔 때만 다시 만든다. 오버레이는 켜져 있을 때 플레이어가 셀을 옮기면 다시 만든다.
- **HUD**: 오른쪽 아래 `MapLabel`에 "셀 cell_0_0 | 위치 x 12, z -3 | 셀 경계 [F3] 꺼짐". 현재 셀은 미러의 본인 위치와 서버의 배치로 계산한다(`ClientView.current_cell_id()`). 맵을 모르거나 월드에 없으면 숨는다.
- **디버그 키**: `ClientPresentationSettings.cell_overlay_key`(기본 F3, 액션 `toggle_cell_overlay`)가 셀 경계 오버레이를 켜고 끈다(로컬 전용, 아무것도 보내지 않는다). `cell_overlay_radius_cells`(3), `cell_overlay_initially_visible`(false). 키 겹침 검사(`assigned_keys`, `keys_shared_with`)에 포함된다: 이 Resource의 키는 열일곱 개가 됐다.
- **미러를 따라가는 표시**: 바닥 아이템 표시(`WorldItemMarkers`)와 좀비 캡슐은 기존대로 미러의 변화(`changed`, `zombie_added`/`zombie_removed`)를 따른다. 범위 밖으로 나간 것은 미러에서 빠지므로 표시도 없어진다. 이벤트 로그는 `zombie_entered`/`zombie_left`를 적지 않는다.
- 새 설정(모두 `ClientPresentationSettings`, 임시): `map_ground_color`, `map_edge_color`, `map_edge_height_m`(3), `map_edge_thickness_m`(0.5), `cell_overlay_key`, `cell_overlay_initially_visible`, `cell_overlay_radius_cells`, `cell_overlay_color`, `cell_overlay_height_m`(0.05), `cell_overlay_label_height_m`(2.5), `cell_overlay_label_pixel_size`, `cell_overlay_label_font_size`. 화면 설명은 docs/11 §2.15.

#### 테스트

`tests/unit/cell_interest_test.gd`(반경·맵 가장자리·음수 좌표, 시그널 순서, 히스테리시스(걸음 수로), 캐릭터 없는 접속자, 여러 접속자, 메모리에 없는 셀, 설정 검증과 조립 검증), `zombie_scope_events_test.gd`(두 전선 이벤트의 형식·검증과 미러 처리), `world_map_presentation_test.gd`(서버 배치의 수용·거부, 바닥·벽·경계선·라벨 계산, HUD 문구, 키), `tests/integration/interest_net_test.gd`(실제 ENet, 500m 맵에 멀리 떨어진 클라이언트 셋: 아이템이 가까운 접속자에게만 있고 걸어 들어오면 생기고 나가면 없어짐 / 늦은 접속자의 접속 데이터 / 일부·전체 내려놓기와 합쳐진 줍기 / 사망 시 내려놓기 / 좀비 이벤트·스냅샷 / 관심 경계를 넘는 좀비가 한 번 나타나고 한 번 사라짐 / 관심 셀 밖 아이템에 대한 조작된 줍기 / 함께 선 두 클라이언트의 일치 / 전투 이벤트 수신자 / `ensure_known` 뒤 조정 / 캐릭터 없는 접속자 / 서버에서 온 맵 배치), `interest_view_test.gd`(실제 클라이언트 세션: 서버 맵 크기의 바닥과 벽, HUD 셀, 걸을 때 표시가 미러를 따라감, 실제 입력 액션으로 오버레이), `interest_measure_test.gd`(측정값 출력, docs/15 §15.2). 고친 기존 테스트는 docs/15 §15.2에 적었다.

#### 다음 티켓(P3-3 보관함, P3-4 구조물)이 알아야 할 것

**구조물은 아직 범위 밖이다(임시, docs/15 P3-056 — P3-5 브랜치에서 해소됨: 아래 순서를 그대로 따랐다, §15.5 "복제 범위")**: 이 절과 따로 병합된 `StructureNetModule`(§15.4)은 관심 셀을 쓰지 않는다. 셀 서비스의 `cell_loaded`/`cell_unloading`을 직접 듣고 `joined_peers()` 전원에게 보내며, 접속 조각에는 메모리의 모든 구조물이 들어 있다. 이 티켓의 변경(접속 스냅샷에서 모듈 조각을 먼저 만드는 순서, 관심 모듈이 첫 번째)과는 서로 영향을 주지 않는다: 그 모듈은 `cell_interest`와 월드 아이템 목록을 읽지 않는다. P3-5가 병합된 뒤 아래 순서대로 범위를 둔다.

셀에 사는 엔티티를 복제하는 모듈은 다음 넷만 하면 된다.

1. 접속 조각(`build_join_fragment(player_id)`)에는 `network.is_cell_of_interest(network.peer_of_player(player_id), cell_id)`인 것만 넣는다(이 시점에 그 접속자의 첫 셀은 이미 정해져 있다: 관심 모듈이 먼저 등록돼 있어야 한다).
2. `on_server_started`에서 `network.cell_interest`(null일 수 있다)의 `cell_gained(peer_id, cell_id)`에 그 셀의 엔티티 전부를 보내는 처리를, `cell_lost`에 전부 빼는 처리를 건다. 셀의 엔티티는 `ServerWorld.cell_index.entities_in_cell(cell_id, kind)`로 얻는다. `_exit_tree`에서 끊는다.
3. 엔티티가 생기거나 바뀌거나 없어질 때는 `network.peers_interested_in(cell_id)`에게만 보낸다(`can_send_to` 확인은 그대로).
4. 엔티티가 셀을 옮겨 다니면(좀비처럼) 2 대신 주기적으로 대조하는 방식을 쓴다(`ZombieNetModule._reconcile`).

요청자에게 주는 결과에는 관심 셀 밖 엔티티의 존재가 드러나지 않게 한다(줍기의 사유 가리기와 같은 규칙).

### 15.3 보관함·수색·테스트 맵 건물(P3-3, docs/00 ADR-026, system id `containers`·`map_content`, 모듈 `ContainerNet`)

서버 규칙·셀·저장·네트워크·클라이언트 미러·임시 표시·키까지다. 플레이어가 짓는 보관 상자는 P3-3b다. **프로토콜 변경 있음**: RPC 아홉 개와 접속 스냅샷의 `modules.ContainerNet` 조각이 새로 생겨 `BuildInfo.PROTOCOL_VERSION`을 15로 올렸다(14는 P3-5, §15.5). 기존 RPC와 메시지 형식은 그대로다.

**정의와 설정**

| 구성 요소 | 계약 |
|---|---|
| `ContainerDefinition` (`resources/definitions/containers/*.tres`) | `definition_id`(snake_case, 저장·전송됨), `display_name`, `slot_count`(묶음 수), `loot_table_id`(`""` = 스스로는 아무것도 생기지 않음: 플레이어가 채우는 상자). 지금 있는 것: `dev_cabinet`(수납장, 8칸, `dev_house`), `dev_crate`(나무 상자, 12칸, `dev_warehouse`) |
| `ContainerCatalog` | `load_directory()`, `add`, `has`, `get_definition`, `definition_ids()`, `max_slot_count()`, `validate_against(loot_tables)`. 서버와 클라이언트 미러(이름, 행 검증)가 같이 쓴다 |
| `LootTable` (`resources/definitions/loot_tables/*.tres`) | `table_id`, `rolls_min`~`rolls_max`(굴림 횟수), `nothing_weight`(꽝의 가중치), 평행 배열 `item_definition_ids`·`weights`·`quantities_min`·`quantities_max`(한 칸 = 한 항목). 굴림 한 번이 찾은 것 하나가 묶음 하나다. `validate()`, `validate_against(item_catalog)`(아이템이 있어야 하고, 최대 수량 ≤ 한 묶음의 최대). 지금 있는 것: `dev_house`, `dev_store`, `dev_clinic`, `dev_warehouse` |
| `LootTableCatalog` | `load_directory()`, `add`, `has`, `get_table`, `validate_against(item_catalog)` |
| `LootRoller` | 순수 함수. `seed_for(world_seed, container_id) -> int`(문자열 `"<시드>|<ID>"`의 SHA-256 앞 15자리 16진수: 엔진 난수·문자열 해시에 의존하지 않는다), `roll(table, roll_seed) -> [{definition_id, quantity}]`(자체 `RandomNumberGenerator`, 같은 입력 → 같은 결과) |
| `ContainerSettings` (`data/tuning/container_settings.tres`) | `interact_range_m`(2.5), `search_duration_sec`(1.5, 행동 시간, 0 = 즉시), `search_interrupted_by_damage`(true), `loot_seed`(20261116, 0~2^53-1), `max_containers_per_cell`(500), `max_pending_events`(4096). `validate()` |
| `ContainerNetSettings` (`data/tuning/container_net_settings.tres`) | `container_intent_rate_per_sec`(8)·`container_intent_burst`(8)(네 의도가 버킷 하나를 같이 쓴다), `rows_per_message`(64), `removals_per_message`(128), `max_mirror_containers`(100000). `validate()`, `validate_against(container_definitions)`(칸 수 ≤ 클라이언트가 받는 내용물 상한 64) |
| `MapContentDefinition` (`resources/definitions/maps/dev_test_map.tres`) | 아래 "맵 정의 형식" |
| `CompositionConfig` | 필드 다섯이 늘었다: `containers`, `container_definitions`, `loot_tables`, `container_net`, `map_content`(기본 **null**). `validate()`가 앞의 넷과, `map_content`가 있으면 그것을 구조물·보관함 정의·루팅 테이블·격자·플레이 영역에 대해 검사한다 |

**런타임 모델(`ContainerInstance`)**: `container_id`(`container_<번호>`, 월드의 `EntityIdGenerator`·`EntityRegistry`, 종류 `container`, 재사용하지 않음), `definition_id`, `cell_id`(복구 때 위치로 다시 정함), `position`(Vector3), `inventory_id`(내용물이 든 보관함 전용 인벤토리), `slot_count`(만들 때의 정의 값), `loot_table_id`, `searched`(한 번 true가 되면 다시 false가 되지 않는다), `source_key`(맵 콘텐츠가 놓은 것이면 `"<map>/<building>/<번호>"`, 같은 키의 보관함은 하나뿐), `created_at`(달력 월드 시간), `loot_seed`(만들 때의 `ContainerSettings.loot_seed`: 설정을 나중에 바꿔도 이미 있는 보관함의 내용물은 바뀌지 않는다), `locked`(지은 사람이 잠갔는지, §15.8). `to_dict()`/`from_dict()`(모양만 검사).

**내용물 = 보관함 전용 인벤토리**(`InventoryService`의 "detached inventory", 티켓 밖의 구조 변경): 보관함의 아이템은 따로 셈하지 않는 보통의 `ItemInstance`이고 위치는 `inventory` + 그 인벤토리 ID다. 그래서 넣기·꺼내기는 `transfer_item(보내는 인벤토리, 아이템, 받는 인벤토리, 수량)`이다: 받는 쪽의 같은 종류 묶음에 먼저 합치고, 남는 것은 빈 칸 하나에 넣고, 다 들어가지 않으면 아무것도 옮기지 않는다. 묶음 일부를 옮기면 받는 쪽에 새 ID가 생긴다(기존 규칙). 새 공개 함수: `create_detached_inventory(capacity)`, `is_detached_inventory`, `spawn_detached_item(inventory_id, definition_id, quantity)`(루팅: 빈 칸에 새 묶음), `detached_snapshot`, `check_detached_snapshot`(아무것도 바꾸지 않는 검증), `restore_detached_snapshot`(저장된 ID·묶음·칸 그대로. 이미 메모리에 있거나 은퇴한 아이템 ID는 건너뛰고 경고), `release_detached_inventory`(셀 해제: ID는 은퇴가 아니라 해제). `to_snapshot()`은 보관함 인벤토리와 그 아이템을 넣지 않는다(주인인 보관함 시스템이 저장한다). 이 여섯 함수는 `transaction_committed`를 내지 않는다(아이템이 주인을 바꾸지 않았다). 넣기·꺼내기의 `transfer_item`은 기존대로 `item_transferred`를 내고, `InventoryNetModule`이 **플레이어 쪽**의 변화를 그 플레이어에게만 보낸다(보관함 인벤토리에는 접속자가 없다).

**`ContainerService`(`scripts/domain/containers/container_service.gd`, `ServerSystem`)**: `ServerComposition`이 전투 뒤에 등록하고(생존·자세가 그 틱에 한 일을 `step()`이 본다), `SurvivalService.player_damaged`(새 시그널: `apply_damage`가 피해를 줄 때마다, 죽이는 한 대 포함, 출혈·허기 등 지속 피해 제외)를 `on_player_damaged`에 잇는다.

- 플레이어 요청: `try_open(world, player_id, container_id)`, `try_close(...)`, `try_take(world, player_id, container_id, item_instance_id, quantity)`, `try_put(...)`, `try_set_lock(world, player_id, container_id, locked)`(§15.8). `quantity`는 1~묶음 수량 또는 `InventoryService.WHOLE_STACK`(0, 묶음 전체). 서버 규칙: `create_container(world, definition_id, position, loot_table_id = "", source_key = "", structure_id = "") -> ActionResult`(행위자·사거리 없음. 메모리에 있는 셀의 어느 위치에나, 언제든. P3-3b의 상자가 마지막 인수에 역참조를 넣는다).
- 검사 순서(먼저 걸린 것이 사유, 거부되면 아무것도 바뀌지 않는다): `not_online` → `player_dead`/`player_resting`(`ServerWorld.player_action_block_reason`) → `unknown_container`(메모리에 없음) → 열기: `too_far`(플레이어의 **서버 위치**에서 보관함 위치까지 3D 거리) → `container_locked`(남이 잠갔음) → `container_already_open`/`container_searching`(이미 이 보관함을 열었거나 수색 중) / 잠그기·풀기: `too_far` → `container_not_owner` → `lock_already_in_state` / 닫기: `container_not_open` / 꺼내기·넣기: `container_not_open` → `container_searching` → `too_far` → `item_not_in_container`(꺼내기: 그 아이템이 이 보관함에 없음) 또는 `item_not_in_inventory`(넣기: 들고 있지 않음) → `bad_quantity`(1 미만이거나 묶음보다 많음) → `inventory_full`(꺼내기) / `container_full`(넣기). 닫기는 행동이 막힌 플레이어도 할 수 있다. 같은 단위를 둘이 꺼내면 먼저 처리된 쪽만 성공하고 다른 쪽은 `item_not_in_container`(묶음이 통째로 갔을 때) 또는 `bad_quantity`(남은 수량이 모자랄 때)다.
- `create_container` 실패: `unknown_container_definition`, `bad_position`(유한하지 않거나 플레이 영역 밖), `unknown_loot_table`, `cell_not_loaded`, `container_source_exists`, `container_limit`, `container_id_failed`. 루팅 테이블이 없는 보관함은 만들 때부터 `searched`다.
- 세션: 플레이어당 하나(다른 보관함을 열면 앞의 것이 `switched`로 닫힌다), 한 보관함에 여럿. 단계는 `searching` → `open`. `step()`이 틱마다 세션을 보고 닫는다: 보관함이 메모리에 없음(`container_unavailable`), 행동이 막힘(`player_dead`, `player_resting`), 사거리 밖(`too_far`). 수색 중 피격은 `interrupted`(설정). 접속 종료는 말없이 지우고(`on_player_offline`), 새 캐릭터 시작은 닫는다.
- 수색과 루팅: 수색되지 않은 보관함을 처음 열면 `search_duration_sec` 동안 `searching`이고 그동안 내용물을 알려 주지 않는다. 시간이 차면 `LootRoller.roll(table, seed_for(container.loot_seed, container_id))`로 한 번 채우고(`searched = true`, `loot_roll_count` 증가), 그 보관함을 수색 중인 **모든** 세션이 함께 `open`이 된다. 굴림 결과가 칸보다 많으면 남는 것은 버리고 경고한다(테이블 검증이 칸 수를 보지 않기 때문이다). 중단된 수색은 아무것도 찾지 못하고 다음에 처음부터다. 수색된 보관함은 누구에게나 바로 열린다.
- 조회: `has_container`, `get_container`, `container_ids`, `container_count`, `has_source`, `container_ids_in_cell`, `public_row(container)`(`{container_id, definition_id, position: [x, y, z], searched, owner_id, locked}`: 내용물·테이블·여는 사람 없음), `owner_of(container)`(지은 사람, 없으면 `""`), `rows_in_cell`, `contents_of(container_id)`(`[{item_instance_id, definition_id, quantity, slot}]`, 칸 순서), `session_phase`, `session_container_id`, `viewers_of`(열어 둔 사람, 수색 중인 사람 제외), `session_count`, `drain_events()`.
- 이벤트(`drain_events`, JSON-safe, 모두 `event_type`·`world_time`·`cell_id`): `container_added`·`container_changed`(공개 행. 생김 / 수색됨·잠기거나 풀림), `container_session`(`player_id`, `container_id`, `phase`: `searching`(+`search_sec`) / `open`(+`items`: 전부) / `closed`(+`reason`)), `container_contents`(`container_id`, `changed`: 지금 안에 있는 바뀐 묶음, `removed`: 빠진 아이템 ID, `viewers`: 그 순간 열어 둔 플레이어). 셀 로딩·해제는 이벤트를 남기지 않는다(해제 때 열려 있던 세션의 `closed`는 남는다).

**월드 셀**(§15.1의 훅 그대로): 보관함은 `ServerWorld.cell_index`에 종류 `container`로 위치의 셀 아래에 들어간다. `to_cell_document`/`restore_cell_document`/`release_cell`을 구현한다(해제: 열어 둔 사람의 세션을 닫고, 보관함 인벤토리와 아이템을 메모리에서 내리고, ID를 레지스트리에서 해제한다). 활성·비활성 훅은 쓰지 않는다(시뮬레이션하지 않는다).

- 복구는 먼저 전부 검증한다: 스키마 버전, 각 보관함의 모양, 정의 존재, 수색되지 않았으면 루팅 테이블 존재, 문서 안의 ID 중복, 내용물(칸 범위·중복·아이템 정의·위치가 그 인벤토리인지, `check_detached_snapshot`). 하나라도 틀리면 아무것도 바꾸지 않는다(그 셀은 로딩되지 않는다).
- 셀 문서에서는 메모리에 있거나 은퇴한 보관함 ID를 건너뛰고 경고한다. 보관함 안의 아이템도 메모리에 있거나(누가 꺼내 갔다) 은퇴했으면(합쳐져 없어졌다) 건너뛴다. 오래된 셀 파일이 복구되는 경우에만 일어나며, 그래서 어떤 순서의 넣기·꺼내기·해제·재로딩·재시작도 아이템을 둘로 만들거나 되살리지 않는다. 월드 문서에서는 같은 경우가 오류다.
- 보관함의 셀은 저장된 `cell_id`가 아니라 위치로 다시 정한다(다른 격자로 나뉜 문서도 읽힌다).
- 새 셀 서비스 함수 둘(티켓 밖의 구조 변경, 맵 시드가 쓴다): `WorldCellService.load_cell_now(world, cell_id) -> bool`(가까이 플레이어가 없어도 그 셀을 지금 PRELOADED로 로딩), `release_cells_now(world, cell_ids) -> Error`(PRELOADED이고 ACTIVE 셀과 이웃하지 않는 셀만, 해제 지연 없이 저장 후 해제. 저장소가 없으면 아무것도 하지 않고 OK).

**저장 배치**: 셀 문서 `systems.containers = {schema_version: 1, containers: [ContainerInstance.to_dict() + items: [ItemInstance.to_dict()]]}`(docs/14 §3 "ContainerInstance"). 셀 문서에 저장되지 않는 보관함(저장소 없는 월드)은 world_state `systems.containers`에 같은 모양으로 들어간다. 보관함이 없으면 두 곳 모두 키가 없다: 이 티켓 전의 저장과 같은 모양이고 그대로 읽힌다. 맵 시드 기록은 world_state `systems.map_content = {schema_version: 1, maps: {<map_id>: {content_version, buildings: [building_id...], complete: bool}}}`. world_state 스키마(4)와 셀 문서 스키마(1)는 바꾸지 않았다. 세션·이벤트는 저장하지 않는다. 넣기·꺼내기가 승인되면 바로 월드 전체를 저장한다(`InventoryNetModule.flush_pending_save`, 줍기·내려놓기와 같다). 열기·수색·닫기는 바로 저장하지 않는다: 저장 전에 서버가 죽어도 같은 시드로 같은 내용물이 다시 나온다.

**맵 콘텐츠(`MapContentService`, system id `map_content`)**: 엔티티를 소유하지 않는다. 건물마다 필요한 셀을 `load_cell_now`로 로딩하고, 구조물 조각을 `BuildingService.place_structure`로 놓은 뒤 바로 `complete_structure`(P3-5의 서버 규칙, docs/15 P3-148: 자재·작업 없이 완공. 투입 자재가 없으니 환급도 없다)로 완공하고(`BuildingService`는 바꾸지 않았다), 보관함을 `create_container`(`source_key` 포함)로 놓고, `seeding_batch_cells`(16)개 셀이 쌓일 때마다 `release_cells_now`로 저장·해제한다. 조각이 `slot_occupied`(배치)·`blocked_by_entity`(완공: 누가 그 변에 서 있음. 남은 청사진은 환급 없이 지운다)로 거부되면 빼고 세고 경고한다. 그 밖의 거부, 셀 로딩·저장 실패는 시드를 멈추고 오류를 돌려준다(맵이 `complete`로 기록되지 않아 다음 호출이 이어서 한다).

- 한 번만: `seed_new_world`(ServerSystem 훅, 새 월드)와 `ensure_seeded(world)`(`WorldPersistence.load_or_create`가 저장된 월드를 복구한 뒤 부른다: 이 티켓 전의 월드, 중간에 멈춘 시드). 완료된 맵은 다시 놓지 않는다. 내용이 바뀌어도(`content_version`) 이미 시드된 월드는 그대로 두고 로그만 남긴다. 저장된 월드에 시드하다 실패하면 서버 시작이 실패한다(`fatal`).
- 조립 입력: `CompositionConfig.map_content`가 null이면 아무것도 놓지 않는다(`from_defaults()`의 기본: 테스트·도구). `GameBootstrap`은 서버를 시작할 때 `MapContentDefinition.load_or_null()`(테스트 맵)을 넣는다. 그래서 기존 테스트에는 건물이 생기지 않는다.
- 진단: `last_seed_report`(건물·구조물·보관함 수, 뺀 조각, 로딩한 셀, 해제 횟수, 걸린 시간 µs).

**맵 정의 형식(`MapContentDefinition` → `MapBuildingDefinition` → `MapContainerPlacement`)**

| 리소스 | 필드 |
|---|---|
| `MapContentDefinition` | `map_id`(월드 저장에 기록), `content_version`(≥ 1), `seeding_batch_cells`(16), `buildings: Array[MapBuildingDefinition]`. `validate()`(ID, 중복, 두 건물은 한 칸 이상 떨어져야 한다: 벽 자리를 같이 쓰지 않도록), `validate_against(structures, container_definitions, loot_tables, grid, world_half_extent_m)`(바닥은 타일 조각, 벽은 막는 변 조각, 문은 문, 보관함 정의·테이블 존재, 건물 전체가 플레이 영역 안) |
| `MapBuildingDefinition` | `building_id`, `building_type`(사람·로그용 이름), `origin_tile`(가장 작은 x·z 타일), `size_tiles`(가로 x · 세로 z 타일), `floor_definition_id`·`wall_definition_id`·`door_definition_id`(기본 `dev_floor`·`dev_wall`·`dev_door`), `door_side`(0 = -Z, 1 = +X, 2 = +Z, 3 = -X), `door_offset`(그 변의 낮은 쪽부터 몇 번째 타일), `loot_table_id`(이 건물 보관함의 테이블, `""` = 보관함 정의의 것), `containers` |
| `MapContainerPlacement` | `definition_id`, `tile_offset`(건물 안 타일, 그 타일 중심에 선다. 타일당 하나), `loot_table_id`(`""` = 건물의 것) |

`MapBuildingPlan`(순수): `structure_pieces(building)`(바닥 w×h + 바깥 변 2(w+h)개, 그중 문 하나), `piece_count`, `door_piece`, `container_position`, `container_source_key`, `footprint`. 테스트 맵: 건물 8채(집 셋 `dev_house`, 가게 `dev_store`, 진료소 `dev_clinic`, 창고·헛간·차고 `dev_warehouse`), 구조물 370개, 보관함 21개, 원점 ±30m 안(셀 넷). 문은 처음에 닫혀 있다(누구나 연다, §15.4).

**네트워크(`ContainerNetModule`, 노드 이름 `ContainerNet`)**: 모든 메시지가 채널 0(`CHANNEL_RELIABLE`), reliable ordered다. 보관함은 월드 상태이고, 클라이언트가 보는 것(행, 세션, 내용물 변화, 결과)이 서버가 정한 순서대로 도착해야 하기 때문이다. `install_net_modules`가 인벤토리·거래 모듈 뒤(관심 모듈 뒤)에 설치한다.

| 방향 | RPC | 채널/모드 | 내용 |
|---|---|---|---|
| C→S | `_rpc_request_container_open(request_id:int, container_id:String)` | 0 reliable | 열기(처음이면 수색) |
| C→S | `_rpc_request_container_close(request_id:int, container_id:String)` | 0 reliable | 닫기 / 수색 그만두기 |
| C→S | `_rpc_request_container_take(request_id:int, container_id:String, item_instance_id:String, quantity:int)` | 0 reliable | 꺼내기(0 = 묶음 전체) |
| C→S | `_rpc_request_container_put(request_id:int, container_id:String, item_instance_id:String, quantity:int)` | 0 reliable | 넣기(0 = 묶음 전체) |
| C→S | `_rpc_request_container_lock(request_id:int, container_id:String, locked:bool)` | 0 reliable | 잠그기 / 풀기(지은 사람만, §15.8) |
| S→요청자 | `_rpc_container_result(request_id:int, ok:bool, reason:String)` | 0 reliable | `reason`은 승인일 때만 `""` |
| S→관심 셀 접속자 | `_rpc_container_rows(rows:Array)` | 0 reliable | 생기거나 수색되거나 잠기거나 풀린 보관함, 셀을 얻었을 때 그 셀의 보관함 |
| S→관심 셀 접속자 | `_rpc_containers_removed(container_ids:Array)` | 0 reliable | 셀을 잃었을 때 그 셀의 보관함(월드에서는 그대로 있다) |
| S→여는 사람 | `_rpc_container_session(container_id:String, phase:String, reason:String, search_sec:float, items:Array)` | 0 reliable | 본인 세션의 단계. `open`이면 내용물 전부 |
| S→열어 둔 사람 | `_rpc_container_items(container_id:String, changed:Array, removed:Array)` | 0 reliable | 넣기·꺼내기로 바뀐 묶음과 빠진 ID |

- 행: `[container_id, definition_id, x, y, z, searched, body, owner_id, locked]`(`body`는 시체가 아니면 `{}`, §15.3.6. `owner_id`는 지은 사람, 없으면 `""`). 내용물 행: `[item_instance_id, definition_id, quantity, slot]`. 접속 조각: `{schema_version: 3, containers: [행, ...]}`(그 접속자의 관심 셀에 있는 것만, 보관함 시스템이 없으면 `{}`).
- 관심 셀(§15.2의 마지막 네 줄 그대로): 접속 조각은 `is_cell_of_interest`로 거르고, `cell_interest.cell_gained`에 그 셀의 보관함 행을, `cell_lost`에 그 ID 묶음을 보내고(`_exit_tree`에서 끊는다), 생김·수색은 `peers_interested_in(cell_id)`에게만 보낸다. 보관함은 움직이지 않으므로 대조는 없다. 셀을 얻거나 잃기 전에 대기 중인 이벤트를 먼저 보내 순서가 섞이지 않게 한다.
- 의도 검증 순서: 접속(`not_joined`) → 인자 타입(`bad_type`) → 요청 번호 ≥ 0(`bad_sequence`) → ID 모양(`bad_container_id`, `bad_item_id`: 빈 문자열이거나 64자 초과), 수량 < 0(`bad_quantity`) → 빈도(`rate_limited`, 네 의도가 버킷 하나) → 규칙. 행위자는 보낸 peer의 플레이어이고 인자에 없다. 위치·소유자·인벤토리·결과는 클라이언트가 보내지 않는다. 모든 거부는 `rejected_intent_count`에 센다(규칙 거부는 `count_rejection`, 경고 로그 없음).
- 순서: 승인된 넣기·꺼내기는 먼저 저장하고, 그다음 바뀐 것(인벤토리 본인 메시지는 트랜잭션 안에서, 내용물 변화는 이 모듈이)을 보내고, 마지막에 결과를 보낸다. 서버 규칙이 스스로 한 일(수색 완료, 세션 종료, 새 보관함)은 그 틱의 `server_physics`에서 보낸다. 이 모듈이 `ContainerService.drain_events()`의 유일한 소비자다.
- 공개(ADR-009): 내용물은 그 보관함을 지금 열어 둔 사람에게만 가고, 수색 중인 사람에게는 끝날 때까지 가지 않는다. 누가 무엇을 열고 있는지는 아무에게도 가지 않는다. 거부 사유 가리기(`public_reason`): 그 보관함이 메모리에 있고 요청자의 관심 셀에 있거나, 거부가 요청자 자신에 관한 것(`not_online`, `player_dead`, `player_resting`, 형식·빈도)이면 그대로, 그 밖은 `unknown_container`. 그래서 관심 셀 밖의 보관함은 "없는 ID"와 구별되지 않는다.
- 진단(서버): `sent_row_message_count`, `sent_removed_message_count`, `sent_session_message_count`, `sent_items_message_count`, `sent_result_message_count`. 클라이언트: `rejected_payload_count`.

**클라이언트 미러(`ClientContainerState`, `ContainerNetModule.client_state`)**: 권한 없음. `containers`(`container_id -> {definition_id, position: Vector3, searched}`), `has_container`, `get_container`, `container_ids`, `container_count`, 본인 세션 `open_container_id()`, `phase()`, `search_sec()`, `contents()`(열려 있을 때만, 칸 순서), 시그널 `changed`, `container_added/changed/removed(id)`, `session_changed`, `contents_changed`, `session_closed(container_id, reason)`. 모든 payload를 검증한다(행 길이·타입, ID 형식·길이 64, 클라이언트가 아는 정의, 유한 좌표, 메시지당 행·ID 256개, 미러 상한, 내용물 행: 수량 ≥ 1·칸 0~63·한 보관함 64묶음, 단계 이름, 수색 시간 0~3600초, 사유 길이). 틀린 행은 세고 건너뛴다. 틀린 접속 조각은 통째로 버리고 미러를 비운다. 열려 있지 않은 보관함의 내용물 변화는 `stale_contents_count`에 세고 버린다. 클라이언트 API: `request_open(container_id)`, `request_close`, `request_take(container_id, item_id, quantity)`, `request_put(...)`(요청 번호를 돌려준다, 보내지 않았으면 0), 시그널 `container_result(request_id, ok, reason)`.

**클라이언트 표시와 키(`scripts/presentation/`)**: 순수 정책 `ContainerIntentPolicy`(`nearest_container_id(origin, containers, max_distance_m)`: 미러에서 가장 가까운 보관함, `open_key_action(phase, candidate)`: 열기/닫기/없음, `can_transfer(phase)`, 커서 `ordered_item_ids`·`index_of`·`resolve`·`step`, 수량 `take_quantity`·`put_quantity`), 문구 `ClientPresentationFormatter.container_display_name`·`container_label`·`build_container_lines`·`format_container_result`·`format_container_closed`, 노드 `ContainerMarkers`(`%Containers` 아래 상자 + 카메라를 향한 라벨, 미러의 행이 바뀔 때만 다시 만든다), HUD `%ContainerLabel`(오른쪽). `ClientView`는 키를 의도로 바꾸기만 한다. 키(`ClientPresentationSettings`, 기본): 열기/닫기 H(`container_open_key`), 커서 J/K, 꺼내기 U, 넣기 I(소지품 커서 Z/X가 가리키는 묶음), Ctrl(`drop_stack_modifier_key`)을 누르고 U/I = 묶음 전체. 한 번에 `container_transfer_quantity`(1)개, 로컬 간격 `container_min_interval_sec`(0.2초), 후보 반경 `container_candidate_range_m`(2.5m, 안내일 뿐 판정은 서버), HUD 줄 `hud_container_line_count`(6). E는 바닥 아이템 줍기만이다. 키 겹침 검사에 다섯 키가 들어가 이 Resource의 키는 스물두 개다. 화면 설명은 docs/11 §2.16.

**테스트**: `tests/unit/container_service_test.gd`(생성·거부, 한 번만의 루팅, 시드·ID 결정성, 수색 시간·동시 수색·중단(떠남·피격·눕기), 넣기·꺼내기의 전부·일부·합치기, 가득 찬 보관함·소지품, 모든 거부 사유, 두 사람이 같은 단위, A가 넣고 B가 꺼냄, 무작위 넣기·꺼내기 보존, 세션 종료), `container_cell_test.gd`(셀 해제 → 재로딩 동일성, 재로딩이 굴리지 않음, 만들 때의 루팅 시드 유지, 월드 문서 왕복, 저장소 없는 월드, 오래된 셀 문서, 문서 검증, 격자 변경, 무작위 넣기·꺼내기·해제·복구 보존), `loot_roll_test.gd`, `map_content_test.gd`(테스트 맵 데이터, 건물 계획, 검증, 조립 입력 기본값, 새 월드 한 번, 시드 구조물이 completed이고 막음, 셀 로딩·해제, 이전 월드, 측정), `container_net_state_test.gd`(미러 검증), `container_presentation_test.gd`(정책·문구·키), `container_measure_test.gd`(측정), `tests/integration/container_net_test.gd`(실제 ENet, 클라이언트 셋: A가 넣고 B가 꺼냄, 내용물은 연 사람에게만, 셀 얻음·잃음·늦은 접속, 위조 요청, 빈도, 수색), `container_persistence_test.gd`(실제 파일: 일부 루팅된 보관함과 넣은 아이템의 재시작, 수색 시점과 무관한 내용물, 서버 월드의 테스트 맵 한 번, 이전 저장의 시드, 재시작 뒤 꺼내기), `container_view_test.gd`(실제 클라이언트 세션의 키·표시).

**P3-3b로 이어진 경계**: 서버 진입점은 `ContainerService.create_container`이고, 루팅 테이블이 없는 정의는 만들 때부터 `searched`라 빈 채로 열린다. P3-3b는 이 경계에 구조물 링크·완공·철거를 붙였으며 자세한 현재 계약은 §15.8이다. 플레이어가 만든 상자도 같은 셀 저장·복제·공개 규칙과 `max_containers_per_cell`(500)을 그대로 받는다. 소유권·잠금은 여전히 없고, 생기면 `ContainerService._use_block_reason`에 검사를 더한다.

**구조물 표시 티켓(P3-4b)이 알아야 할 것**: 테스트 맵 건물(구조물 370개)은 서버에 있고 `StructureNet`으로 복제되지만 아직 화면에 그려지지 않는다: 지금 클라이언트에서는 보관함 상자만 허공에 보이고 벽은 보이지 않는데 서버는 막는다(플레이어가 보이지 않는 벽에 부딪힌다). 보관함 위치는 타일 중심(`StructureGrid.tile_center`)이므로 바닥 메시 위에 그대로 놓인다.

### 15.3.1 넓은 맵과 생성 건물(F-33, docs/00 ADR-029, system id `procedural_map`)

사용자 지시(2026-11-23): "맵에 크기를 광활하게 해야해 집이 엄청 많아야해 프로젝트 좀보이드 처럼". 규모와 느낌만 따른다. 배치는 이 프로젝트가 새로 만든 규칙이고 다른 게임의 맵·지명·배치를 옮기지 않는다. 서버 규칙·셀·저장까지다. **프로토콜 변경 없음**: 생성된 건물은 보통 구조물·보관함·좀비이고 기존 `StructureNet`·`ContainerNet`·`ZombieNet`이 관심 셀 단위로 보낸다. 클라이언트는 맵 정의를 읽지 않으므로 고칠 것이 없었다(묶음 그리기 갱신만 프레임당 한 번으로 모았다, 아래 "클라이언트"). `BuildInfo.PROTOCOL_VERSION`은 그대로다. 수치는 전부 임시다(docs/15 §23).

**월드 크기**: 기본 월드가 500m × 500m에서 **4km × 4km**가 됐다(`GameplaySettings.world_half_extent_m` 2000, `WorldCellSettings.bounds_*_m` ±2000). 셀은 50m 그대로라 격자는 80 × 80 = 6400칸이다. 셀마다 미리 잡는 메모리는 없다(메모리에 있는 셀만 사전에 있다, §15.1). 손으로 만든 테스트 맵(건물 8채, §15.3)은 월드 가운데 그대로 있고 시작 마을이 된다.

**정의와 설정**

| 구성 요소 | 계약 |
|---|---|
| `ProceduralMapSettings` (`data/tuning/procedural_map_settings.tres`) | `world_seed`(새 월드의 시드, 0 = 월드마다 무작위), `reserved_half_extent_m`(250: 원점 둘레 이 정사각형에 닿는 셀에는 아무것도 만들지 않는다), 마을(`home_town_radius_m` 500, `town_count` 12, 반지름 120~450m, 마을 사이 빈 땅 250m, 자리 찾기 64번, 블록·필지가 채워질 확률은 중심 95·90% → 가장자리 60·60%, 중심 35% 안쪽 블록의 50%는 상업 블록), 시골(`roadside_farm_percent` 22, `wild_building_per_10000` 120, `farm_extra_building_percent` 35), 블록(`road_half_width_m` 3, `yard_margin_tiles` 2, `place_floors` 꺼짐), 좀비(마을 셀당 최대 2마리 각 35%, 길가 8%, 그 밖 3%), 배치(`max_pieces_per_tick` 24), `archetypes`. `validate()`, `validate_against(구조물, 보관함 정의, 루팅 테이블, 격자, 셀 크기, 맵 콘텐츠)`: 건물 종류가 가리키는 정의가 있고 종류가 맞는지, 셀 크기가 타일의 정수배인지, 블록에 건물이 들어갈 자리가 있는지, 손으로 만든 맵이 예약 구역 안에 있는지. `CompositionConfig.validate()`가 부른다 |
| `ProceduralBuildingArchetype` | 건물 종류 하나: `archetype_id`, `building_type`, `zone`(주거·상업·시골), `weight`, 크기 범위(긴 변, 짧은 변), `room_span_tiles`·`max_partitions`(안벽), `loot_table_id`, 보관함 정의 목록과 개수 범위, 바닥·벽·문 정의. 기본 12종: 작은 집, 가족 집, 큰 집, 마당 창고, 상점, 진료소, 창고, 철물점, 농가, 헛간, 연장 창고, 오두막. 루팅 테이블은 기존 일곱 개를 쓴다 |

**생성기(`ProceduralMapGenerator`, 순수)**: 월드·노드·시계를 모른다. `(설정, 시드, 셀 크기, 맵 경계, 플레이 영역, 타일 크기)`로 만들고, 같은 입력이면 어느 셀을 언제 먼저 묻든 같은 결과다. 난수는 `sha256("f33|버전|시드|라벨")` 앞 60비트를 시드로 한 `RandomNumberGenerator`이고 확률은 정수 주사위다.
- 맵 전체에 대해 미리 하는 일은 마을 목록과 길가 셀 표뿐이다(0.4ms).
- 마을: 셀 모서리(네거리)를 중심으로 한 원. "집 마을" 하나가 원점에 있고(예약 구역 바깥 고리가 시작 마을의 변두리가 된다), 나머지는 반지름을 굴린 뒤(작은 마을이 더 많다) 다른 마을과 겹치지 않는 자리를 찾는다. 못 찾으면 그 마을은 없다.
- 길: 모든 셀 경계가 길이다. 경계 양쪽 `road_half_width_m`은 비워 두므로 셀 하나가 블록 하나이고, **건물은 셀 경계를 넘지 않는다**(셀 하나를 이웃 없이 만들 수 있는 이유). 마을 사이 길은 앞서 만든 가장 가까운 마을까지 셀 경계를 따라 ㄱ자로 잇고, 그 길 양쪽 셀이 "길가"다. 길의 포장 표면은 아직 없다(땅이 비어 있을 뿐이다).
- 셀 종류 `CellKind`: OUTSIDE(플레이 영역에 온전히 들어가지 않음), RESERVED, TOWN, ROADSIDE, WILD.
- 블록: 필지 격자로 자른다(주거 2×2·3×2·2×3·3×3, 상업 2×1·1×2·2×2, 농장 2×2, 외딴 건물 1×1). 필지마다 그 구역의 건물 종류 중 들어가는 것을 가중치로 고르고, 마당을 두고 놓는다. 문은 길 쪽 변의 모서리가 아닌 칸. 긴 변을 `room_span_tiles`마다 안벽으로 자르고 안벽마다 문 하나. 보관함은 바깥벽에 붙은 타일(바깥문 안쪽 타일 제외).
- 좀비: 셀이 처음 만들어질 때 한 번, 길 띠 위(건물이 설 수 없는 타일)에 둔다.
- `plan_cell(cell) -> ProceduralCellPlan`(건물 `ProceduralBuilding` 배열 + 좀비 위치), `cell_kind`, `town_of`, `towns()`, `roads()`, `min_cell()`·`max_cell()`, `count_summary()`(맵 전체를 세는 도구용), `building_id_of(cell, index)`(`gen_n12_p3_0` = 셀 (-12, 3)의 0번 건물).
- `ProceduralBuilding`: 바깥 껍데기와 보관함은 `MapBuildingDefinition` 그대로(`MapBuildingPlan`이 조각으로 바꾼다), 안벽·안문은 `interior_pieces`. `pieces(place_floors)`, `footprint()`, `summary()`.
- `GENERATOR_VERSION`(1): 같은 시드가 다른 배치를 내게 되면 올린다.

기본 설정·기본 시드의 맵: 마을 12개(집 마을 포함, 반지름 136~500m), 마을 셀 1384, 길가 셀 322, 건물이 있는 셀 1130, **건물 4361채**(집 3677, 창고류 452+98, 상점 105, 진료소 29), 보관함 9940개, 구조물 조각 143,102개(바닥을 깔면 383,449개), 처음 놓이는 좀비 1122마리. 한 셀의 최대 조각 수 327(상한 `max_structures_per_cell` 4000).

**배치(`ProceduralMapService`, 서버 시스템, 맵 콘텐츠 뒤·NPC 앞에 등록)**
- **월드를 만들 때는 아무것도 놓지 않는다.** 시드만 정한다. `WorldCellService`가 셀을 메모리로 올리면(LOADING → PRELOADED, `cell_state_changed`) 그 셀의 계획을 묻는다. 계획이 비면 아무 흔적도 남기지 않는다(기록도, 저장 파일도 없다). 아니면 줄에 세운다.
- 줄은 `step()`에서 틱마다 `max_pieces_per_tick` 조각씩 짓는다(건물 하나의 조각 → 그 건물의 보관함 → 다음 건물 … → 좀비 → 완료). 셀이 ACTIVE가 될 때 플레이어가 그 셀이나 이웃 셀에 있으면 그 자리에서 끝까지 짓고(사람 둘레에 벽이 솟지 않게), 아니면 줄 맨 앞으로 보낸다. 미리 올리는 고리(반경 3)가 활성 영역(반경 2)보다 한 칸 넓어서, 걸어서 닿는 셀은 닿기 훨씬 전에 끝나 있다.
- 저장 중(SAVING)인 셀은 짓지 않고 기다린다: 셀 문서가 이미 잘린 뒤에 놓은 조각은 저장되지 않은 채 메모리에서 내려가기 때문이다. 저장이 끝나 셀이 남으면 이어 짓고, 내려갔다 오면 저장된 기록부터 잇는다.
- 놓는 길은 각 시스템의 서버 규칙이다: `BuildingService.place_completed_structure`(새 진입점, 아래), `ContainerService.create_container`(출처 키 `procedural/<건물 id>/<번호>`), `ZombieService.spawn_zombie`(`has_spawn_room()`으로 먼저 묻는다). 자리가 찼거나 변에 누가 서 있는 조각, 좀비 상한에 걸린 좀비는 빼고 센다(`skipped_structures`, `skipped_zombies`).
- **셀마다 한 번**: 셀 문서 `systems.procedural_map` = `{schema_version: 1, generator_version, buildings_done, pieces_done, complete}`. 구조물과 같은 세대에 저장되므로 재시작이나 셀 재로딩이 같은 조각을 두 번 놓지 않고, 플레이어가 바꾼 것(철거한 벽, 비운 보관함)은 그대로 남는다. 반쯤 짓다 내려간 셀은 다시 올라올 때 다음 조각부터 잇는다. 완료된 셀은 생성기나 설정이 바뀌어도 가진 것을 지킨다. 다른 생성기 버전으로 반쯤 지어진 셀은 그대로 완료로 친다(경고 로그).
- **월드 문서** `systems.procedural_map` = `{schema_version: 1, world_seed: "<정수 문자열>", generator_version}`. 월드는 만들어질 때의 시드를 지킨다(설정의 시드가 바뀌어도). 설정이 없는 조립(테스트·도구의 기본)은 아무것도 만들지 않고 아무것도 저장하지 않는다.
- 다른 시스템용 조회: `generator()`(셀을 올리지 않고 어디에 어떤 건물이 있는지 묻는다. F-28이 NPC가 살 집을 고를 때 쓴다), `world_seed()`, `pending_cell_count()`, `is_cell_complete(cell_id)`, `finish_pending(world)`(테스트·도구), 진단 카운터.
- 조립: `CompositionConfig.procedural_map`(기본 null). 전용 서버만 `GameBootstrap`에서 기본 설정을 넣는다(맵 콘텐츠와 같은 방식).

**이전 월드(500m로 저장된 월드)**: 그대로 읽힌다. 셀 격자 서명(경계)이 달라져 첫 시작에 한 번 다시 나누지만(§15.1), 셀 id는 경계와 무관해서 내용은 같은 셀에 남는다. 옛 영역(±250m)은 예약 구역이라 생성기가 건드리지 않는다: 시작 마을과 플레이어가 지은 것은 그대로다. 월드 문서에 시드가 없으므로 첫 시작에 설정의 시드를 받아 그때부터 지킨다. 옛 경계 너머의 셀은 처음 올라올 때 생성된다. 저장 스키마 버전은 바꾸지 않았다(새 시스템 문서가 더해질 뿐이다). F-33 이전 빌드는 이 저장의 `procedural_map` 문서를 "등록되지 않은 시스템"으로 무시하지만 월드 크기가 달라 권하지 않는다.

**같이 고친 것**
- `BuildingService.place_completed_structure(world, definition_id, tile, rotation)`: 완공된 채로 놓는 서버 규칙. 검사는 `place_structure`와 같고 변을 막는 조각은 `blocked_by_entity`도 본다. 이벤트는 완공된 행을 실은 `structure_placed` 하나, 로그는 debug. (테스트 맵 배치는 전처럼 놓기 + `complete_structure`다.)
- `ZombieService.has_spawn_room()`.
- `WorldCellIndex`: 셀 안의 엔티티를 종류별로도 들고 있다. `count_in_cell(cell, kind)`와 `entities_in_cell(cell, kind)`가 그 셀의 모든 엔티티를 훑던 것을 그 종류만 보게 했다(구조물이 수백 개인 셀에서 조각을 놓을 때마다 전부 세던 비용: 조각당 280~600µs → 57~78µs). 결과는 같다.
- `WorldCellSettings.max_preload_loads_per_refresh` 4 → 2: 탐험한 마을 셀 하나를 파일에서 올리는 데 중앙값 약 13ms가 들어, 한 번의 확인에 올리는 바깥 고리 셀 수를 줄였다.
- 클라이언트 `StructureVisuals`: 미러의 `changed`마다 모든 묶음을 다시 만들던 것을, 표시만 해 두고 다음 `update_focus()`(매 프레임)나 조회 때 한 번 만든다(`flush()`). 마을 하나가 한 프레임에 행 메시지 수십 개로 들어온다. 진행률 라벨도 미완성 구조물만 훑는다.

**테스트**: `tests/unit/procedural_map_generator_test.gd`(설정 검증, 같은 시드 = 같은 맵(순서 무관), 다른 시드 = 다른 맵, 마을 여러 개·건물 1500채 이상, 시작 마을과 맵 밖은 비어 있음, 모든 건물이 자기 블록 안·서로 떨어짐·문 수), `procedural_map_service_test.gd`(월드 생성 때 0개, 플레이어 둘레 셀의 즉시·틱 배치, 벽이 실제로 막음, 내렸다 올려도 한 번만(철거한 벽 유지), 반쯤 지은 셀 이어 짓기, 빈 셀은 흔적 없음, 두 월드 같은 시드 = 같은 조각, 시드 유지, 설정 없으면 없음, 좀비 한 번·상한), `tests/integration/procedural_map_persistence_test.gd`(실제 파일·재시작: 생성된 셀과 시드 유지, 500m로 저장된 월드가 4km 설정에서 읽히고 자람), `procedural_map_measure_test.gd`(측정, docs/15 §23).

### 15.4 격자 구조물: 바닥·벽·문(P3-4a, docs/00 ADR-024, system id `building`, 모듈 `StructureNet`)

서버·네트워크·클라이언트 미러까지다. 구조물을 화면에 그리는 것과 건축 모드 입력은 P3-4b, 청사진·자재·작업 진행은 P3-5, 길찾기와 시야 차단은 P3-6이다. **프로토콜 변경 있음**: RPC 여섯 개와 접속 스냅샷의 `modules.StructureNet` 조각이 새로 생겨 `BuildInfo.PROTOCOL_VERSION`을 12로 올렸다(11은 P2-T16의 거래, §14.30). 기존 RPC와 메시지 형식은 그대로다.

**정의와 설정**

| 구성 요소 | 계약 |
|---|---|
| `StructureDefinition` (`resources/definitions/structures/*.tres`) | `definition_id`(snake_case), `display_name`, `placement`(`TILE` 타일을 채움 / `EDGE` 타일의 변에 섬 / `FURNITURE` 타일 위에 섬, f12-workbench), `blocks_movement`(변 조각만 가능), `see_through`(막는 조각이 몸만 막는다, f12-window-fence-bed), `two_tiles`·`rest_recovery`(침대, §15.4.1), `is_door`(변 조각만 가능), `max_health`, `description`(건축 메뉴에 나오는 한두 문장, f12-build-menu), `build_costs`(`{아이템 정의 ID: 수량}`, P3-4a에서는 기록만). 처음에 있던 것: `dev_floor`(타일), `dev_wall`(변, 막음), `dev_door`(변, 막음, 문). 개발용 자리 표시이고 비용은 비어 있다 |
| `StructureCatalog` | `ItemCatalog`와 같은 모양: `load_directory()`, `add`, `has`, `get_definition`, `definition_ids()`, `validate_against(item_catalog)`(비용에 적힌 아이템이 있어야 한다). 서버 규칙과 클라이언트 미러가 같이 쓴다 |
| `BuildingSettings` (`data/tuning/building_settings.tres`) | `grid_module_m`(1.0), `placement_range_m`(4.0), `demolish_range_m`(4.0), `door_interact_range_m`(2.5), `instant_completion`(true: 임시 규칙), `door_starts_open`(false), `blocker_clearance_m`(0.3), `max_structures_per_cell`(4000), `default_material_quality`(1.0), `collision_skin_m`(0.05, 모듈의 절반보다 작아야 한다), `sliding_mover_kinds`(`["player"]`), `max_pending_events`(4096). `validate()` |
| `StructureNetSettings` (`data/tuning/structure_net_settings.tres`) | 의도별 빈도(배치 4/s·버스트 8, 철거 4/s·8, 문 4/s·4), `rows_per_message`(64), `removals_per_message`(128), `max_mirror_structures`(200000), `persist_on_place_and_demolish`(true), `persist_on_door_change`(false) |
| `CompositionConfig` | 필드 셋이 늘었다: `building`, `structures`, `structure_net`. `validate()`가 셋을 검사한다 |

**격자(`StructureGrid`, 순수 수학, 노드 없음)**

- 타일 `(tx, tz)` = `[tx·m, (tx+1)·m)`. `tile_of(position)`, `tile_center(tile)`.
- 자리(slot)는 `Vector3i(x, z, layer)`다. `TILE`: 타일 `(x, z)` 자체. `EDGE_LOW_X`: 타일 `(x, z)`의 x가 작은 쪽 변(선분 `x = x·m`, `z ∈ [z·m, (z+1)·m]`). `EDGE_LOW_Z`: z가 작은 쪽 변. 두 타일 사이의 변은 좌표가 큰 타일의 "낮은 쪽 변" 하나로만 표현되므로 변 하나에 자리 하나다. `FURNITURE`(f12-workbench): 타일 `(x, z)` 위에 서는 가구(보관 상자, 작업대)의 자리. 같은 타일의 `TILE`과 짝이고(`across_tile`), 둘이 함께 있을 수 있는지는 `StructureDefinition.shares_tile_with`가 정한다: 바닥과 가구는 되고, 타는 조각(모닥불)은 무엇과도 안 된다(`slot_occupied`).
- `slot_of(placement, tile, rotation)`: 변 조각은 회전 0 = -Z 변, 1 = +X 변, 2 = +Z 변, 3 = -X 변(`SIDE_DIRECTIONS`). `slots_of(definition, tile, rotation)`(조각이 쓰는 자리 전부: 침대는 둘), `anchor_of(definition, tile, rotation)`(조각의 가운데: 구조물까지의 거리는 모두 이 점으로 잰다), `slot_key(slot)`(정수 키), `slot_anchor(slot)`(타일 중심 또는 변의 중점), `slot_home(slot)`(자리 이름이 된 타일의 중심: 어느 월드 셀에 속하는지 정한다), `edge_ends`, `distance_to_edge`, `is_tile_inside(tile, half_extent)`, `MAX_TILE_COORD`(±1,000,000).
- `resolve_step(from, to, blocking, skin_m, slide) -> Vector3`: 막는 변 집합을 넘지 못하는 걸음의 끝점. 걸음이 지나는 타일만 따라가며(타일을 하나 넘을 때마다 사전 조회 한 번) 처음 만나는 막힌 변 앞 `skin_m` 지점에서 멈춘다. 이미 그보다 가까우면 제자리다(뒤로 밀지 않는다: 밀면 변 가까이에서 멈춘 걸음이 다음 틱에 튄다). `slide`면 남은 걸음 중 변과 나란한 성분으로 한 번 더 나아간다. 격자 꼭짓점을 정확히 지나는 걸음은 꼭짓점을 도는 두 길이 모두 막혔을 때만 막힌다. 선 위의 점은 좌표가 큰 쪽 타일에 있다. 막는 변이 하나도 없으면 `to`를 그대로 돌려준다. 계산은 64비트로 하고, 32비트로 저장될 끝점을 다시 따라가 확인한다(반올림으로 막힌 변을 넘게 되면 움직이지 않는다).

**런타임 모델(`StructureInstance`)**: docs/04 §4의 필수 필드 그대로다. `structure_id`(`structure_<번호>`, 월드의 `EntityIdGenerator`·`EntityRegistry`, 종류 `structure`), `definition_id`, `owner_shelter_id`(지금은 항상 `""`), `cell_id`, 변환 = `tile`(Vector2i) + `rotation`(0~3), `construction_state`(`blueprint`, `constructing`, `completed`, `damaged`, `destroyed`), `health`, `material_quality`, `inventory_costs`, `connections`(지금은 항상 빈 배열), `last_modified_at`(달력 월드 시간), 그리고 `placed_by`(배치한 플레이어 ID, 서버 규칙이 놓았으면 `""`), `door_open`. `is_standing()` = completed 또는 damaged. `to_dict()`/`from_dict()`(모양만 검사한다. 정의 존재·체력 상한·자리는 서비스가 검사한다).

**`BuildingService`(`scripts/domain/building/building_service.gd`)**: `ServerComposition`이 좀비 뒤, 전투 앞에 등록한다. `step()`은 없다(요청에만 반응한다).

- 플레이어 요청: `try_place(world, player_id, definition_id, tile, rotation)`, `try_demolish(world, player_id, structure_id)`, `try_set_door(world, player_id, structure_id, open)`. 서버 규칙(행위자·사거리 없음): `place_structure(world, definition_id, tile, rotation, placed_by = "")`, `remove_structure(world, structure_id)`, `set_door_open(world, structure_id, open)`.
- 배치 검사 순서(먼저 걸린 것이 사유, 거부되면 아무것도 바뀌지 않는다): `not_online` → `player_dead`/`player_resting`(`ServerWorld.player_action_block_reason`) → `unknown_structure_definition` → `bad_rotation` → `out_of_bounds`(타일 전체가 플레이 영역 안) → `too_far`(플레이어의 **서버 위치**에서 기준점까지) → `cell_not_loaded` → `slot_occupied` → `blocked_by_entity`(막는 조각의 변에서 `blocker_clearance_m` 안에 살아 있는 플레이어나 살아 있는 좀비) → `structure_limit`. 좌표가 정수 타일이라 "격자에서 벗어난 요청"은 표현할 수 없다(네트워크에서는 정수가 아니면 `bad_type`). 같은 자리의 요청 둘은 서버 처리 순서대로 하나만 통과하고 다른 하나는 `slot_occupied`다(docs/04 §10).
- 철거: `not_online` → 행동 차단 → `unknown_structure`(메모리에 없는 셀의 구조물 포함) → `not_owner` → `too_far`. 철거된 ID는 은퇴한다(tombstone).
- 문: `not_online` → 행동 차단 → `unknown_structure` → `not_a_door` → `too_far` → `structure_not_usable`(서 있지 않음) → `door_already_in_state` → `blocked_by_entity`(닫을 때만). 요청은 토글이 아니라 원하는 상태다.
- 조회: `has_structure`, `get_structure`, `structure_ids`, `structure_count`, `structure_id_at(slot)`, `is_edge_blocked(slot)`, `blocking_edge_count`, `slot_of_structure`, `public_row(structure)`, `rows()`, `rows_in_cell(world, cell_id)`, `structure_ids_in_cell`, `grid`, `drain_events()`.
- 이벤트(`drain_events`, JSON-safe): `structure_placed`, `structure_changed`(`cause: "door"`), `structure_removed`. 모두 `event_type`, `world_time`, `player_id`(서버 규칙이면 `""`), `cell_id`와 공개 행(`structure_id`, `definition_id`, `x`, `z`, `rotation`, `state`, `door_open`, `health_fraction`)을 가진다. 셀 로딩·해제는 이벤트를 남기지 않는다.
- 막는 변 집합: 정의가 `blocks_movement`이고 `is_standing()`이며 (문이면) 닫혀 있는 구조물의 변. 청사진은 자리만 차지한다.

**이동 충돌 seam**(티켓 밖의 구조 변경): `ServerSystem`에 훅 둘이 추가됐다.

- `constrains_movement() -> bool`(기본 false): 등록할 때 한 번 묻는다. true인 시스템만 걸음마다 불린다.
- `resolve_movement_step(mover_kind, from, to) -> Vector3`(기본 `to`): 그 시스템의 장애물 때문에 걸음이 끝나는 곳.
- `ServerWorld.resolve_movement(mover_kind, from, to) -> Vector3`: 걸음을 막는 시스템들을 등록 순서대로 거친다. 엔티티를 움직이는 쪽은 이것만 부르고 구조물을 모른다. `ServerWorld.step_movement`(플레이어, `ENTITY_KIND_PLAYER`)와 `ZombieService._move`(좀비, `ENTITY_KIND_ZOMBIE`)가 부른다. 걸음을 막는 시스템이 없거나 막는 변이 없으면 결과는 이 티켓 전과 비트 단위로 같다.
- 좀비: 막힌 걸음은 `obstructed_move_count`(새 진단 값)에 세고 로그를 남기지 않는다. 배회·수색 중이던 좀비는 그 목표를 버린다(다음 목표를 기다린다). 추격·조사 중인 좀비는 벽 앞에 서서 계속 민다(틱당 타일 한두 칸 조회). 좀비의 시야와 근접 공격은 아직 구조물에 막히지 않는다(P3-6).

**월드 셀**(§15.1의 훅 그대로): 구조물은 `ServerWorld.cell_index`에 종류 `structure`로, `slot_home`이 속한 셀 아래에 들어간다(셀 경계 위의 변은 좌표가 큰 쪽 셀: 자리 하나는 항상 셀 하나에 속한다). `to_cell_document`/`restore_cell_document`/`release_cell`을 구현한다. 활성·비활성 훅은 쓰지 않는다(구조물은 시뮬레이션되지 않는다). 메모리에 없는 셀에는 지을 수 없다(`cell_not_loaded`: 그 셀의 점유 상태를 모른다).

- 복구는 먼저 전부 검증한다: 스키마 버전, 각 구조물의 모양, 정의 존재, 체력 ≤ 정의의 최대 체력, 문이 아닌데 열려 있지 않은지, 문서 안의 ID·자리 중복. 하나라도 틀리면 아무것도 바꾸지 않고 오류를 돌려준다(그 셀은 로딩되지 않는다).
- 셀 문서에서는 이미 메모리에 있는 ID, 은퇴한 ID, 메모리의 다른 구조물이 차지한 자리의 구조물을 건너뛰고 경고를 남긴다(오래된 셀 파일이 복구된 경우). 월드 문서에서는 같은 경우가 오류다.
- 구조물의 셀은 저장된 `cell_id`가 아니라 자리로 다시 정하므로, 다른 격자로 나뉜 문서도 그대로 읽힌다(`ServerWorld.repartition_from`).

**저장 배치**: 셀 문서 `systems.building = {schema_version: 1, structures: [StructureInstance]}`(docs/14 §3). 셀 문서에 저장되지 않는 구조물(저장소 없는 월드, 메모리 저장소의 메모리에 있는 셀)은 world_state `systems.building`에 같은 모양으로 들어간다. 구조물이 하나도 없으면 두 곳 모두 키 자체가 없다: P3-4a 전의 저장과 같은 모양이고, 그런 저장은 그대로 읽힌다. world_state 스키마(4)와 셀 문서 스키마(1)는 바꾸지 않았다(시스템 문서가 하나 늘었을 뿐이다). 이벤트는 저장하지 않는다.

**네트워크(`StructureNetModule`, 노드 이름 `StructureNet`)**: 채널 0(`CHANNEL_RELIABLE`), reliable ordered. 구조물은 월드 상태이고 추가·변경·제거가 서버 순서대로 도착해야 하기 때문이다.

| 방향 | RPC | 채널/모드 | 내용 |
|---|---|---|---|
| C→S | `_rpc_request_place(request_id:int, definition_id:String, x:int, z:int, rotation:int)` | 0 reliable | 배치 의도 |
| C→S | `_rpc_request_demolish(request_id:int, structure_id:String)` | 0 reliable | 철거 의도 |
| C→S | `_rpc_request_door(request_id:int, structure_id:String, open:bool)` | 0 reliable | 문을 열어 달라/닫아 달라(원하는 상태) |
| S→요청자 | `_rpc_structure_result(request_id:int, ok:bool, reason:String, structure_id:String)` | 0 reliable | `reason`은 승인일 때만 `""`, `structure_id`는 승인일 때만 채워진다 |
| S→전체 | `_rpc_structure_rows(rows:Array)` | 0 reliable | 생기거나 바뀐 구조물의 행(미러가 ID로 추가와 변경을 구분한다) |
| S→전체 | `_rpc_structures_removed(structure_ids:Array)` | 0 reliable | 철거됐거나 메모리에서 내려간 구조물 |

- 행(wire row): `[structure_id, definition_id, x, z, rotation, state, door_open, health_fraction]`. 접속 조각: `{schema_version: 1, structures: [행, ...]}`(서버 메모리에 있는 구조물 전부, 건축 시스템이 없으면 `{}`).
- 의도 검증 순서: 접속(`not_joined`) → 인자 타입(`bad_type`) → 요청 번호 ≥ 0(`bad_sequence`) → ID·숫자의 모양(`bad_definition_id`, `bad_structure_id`, `out_of_bounds`(좌표 ±1,000,000 밖), `bad_rotation`) → 의도별 빈도(`rate_limited`) → 규칙(`BuildingService`: 사거리·겹침·권한·상태). 행위자는 보낸 peer의 플레이어이고 인자에 없다. 위치·소유자·비용·결과는 클라이언트가 보내지 않는다. 모든 거부는 `NetworkService.rejected_intent_count`에 세고, 요청 번호를 쓸 수 있으면 요청자에게 결과를 보낸다.
- 승인된 요청은 먼저 전체에 복제하고 그다음 요청자에게 결과를 보낸다(같은 순서 채널). 서버 규칙이 직접 만든 변화는 다음 서버 틱에 복제된다. 이 모듈이 `BuildingService.drain_events()`의 유일한 소비자다.
- 셀: `WorldCellService.cell_loaded`에서 그 셀의 구조물을 행으로, `cell_unloading`에서 ID 묶음으로 보낸다(P3-1의 아이템·좀비와 같은 방식).
- 범위: 서버 메모리에 있는 구조물 전부를 접속자 전원에게 보낸다(클라이언트별 범위는 P3-2). P3-5 브랜치에서 바뀜: 위 "셀" 항목과 이 항목은 §15.5 "복제 범위"로 대체됐다(관심 셀로 거름, `cell_loaded`/`cell_unloading`을 직접 듣지 않음).
- 저장: 배치·철거가 승인되면 바로 월드를 저장한다(`persist_on_place_and_demolish`). 문 여닫기는 바로 저장하지 않는다(자동 저장·셀 해제·종료 저장에 들어간다).

**클라이언트 미러(`ClientStructureState`, `StructureNetModule.client_state`)**: 권한 없음. `structures`(`structure_id -> {definition_id, tile: Vector2i, rotation, state, door_open, health_fraction}`), `structure_ids()`, `has_structure`, `get_structure`, `structure_count`, `slot_of(id)`, `structure_id_at(slot)`, 시그널 `changed`, `structure_added(id)`, `structure_changed(id)`, `structure_removed(id)`. 모든 payload를 검증한다(행 길이와 타입, ID 형식과 길이, 클라이언트가 가진 정의인지, 좌표·회전 범위, 상태 이름, 문이 아닌데 열려 있지 않은지, 체력 비율 0~1, 메시지당 행 256개·ID 256개, 미러 상한). 틀린 행은 세고(`rejected_payload_count`) 건너뛴다. 틀린 접속 조각은 통째로 버리고 미러를 비운다. 모르는 ID의 제거는 오류가 아니다(`unknown_removal_count`). 클라이언트 API: `request_place(definition_id, tile, rotation)`, `request_demolish(structure_id)`, `request_door(structure_id, open)`(요청 번호를 돌려준다), 시그널 `structure_result(request_id, ok, reason, structure_id)`.

**테스트**: `tests/unit/structure_grid_test.gd`(타일·자리·회전·거리, 걸음 추적: 양쪽에서 막힘, 긴 걸음, 꼭짓점 대각선, 미끄러짐, 무작위 걸음 4000개), `building_service_test.gd`(정의·설정, 필수 필드, 거부 사유 전부, 한 자리 두 요청, 청사진 규칙, 문, 철거, 플레이어·좀비 이동), `building_cell_test.gd`(셀 색인, 해제 → 재로딩 동일성, 월드 문서 왕복, 복구 검증, 격자 변경, 구조물 한 개의 저장 형식), `structure_net_state_test.gd`(미러 검증), `building_measure_test.gd`(측정값 출력), `tests/integration/structure_net_test.gd`(두 클라이언트가 같은 구조물을 봄, 문, 한 자리 요청 셋, 위조 요청, 빈도 제한, 늦은 접속, 셀 해제·재로딩, 저장 → 재시작 → 복구), `building_persistence_test.gd`(실제 파일: 메모리에 있는 셀과 해제된 셀, 구조물 없는 저장, 격자 변경).

**P3-4b(클라이언트 표시·건축 모드 입력)가 알아야 할 것**: (1) 읽을 곳은 `StructureNetModule.client_state`와 그 시그널 넷, 보낼 곳은 `request_place`/`request_demolish`/`request_door`, 답은 `structure_result`다. (2) 월드 위치는 `StructureGrid`로 구한다: 타일 조각은 `tile_center(tile)`, 변 조각은 `slot_anchor(slot_of(id))`와 회전(0 = -Z 변 … 3 = -X 변). 클라이언트에는 `BuildingSettings`가 없으므로 모듈 크기를 `CompositionConfig.building.grid_module_m`에서 받아 `StructureGrid`를 만들어야 한다(서버와 같은 리소스 파일). (3) 미리보기의 유효·무효 표시는 클라이언트가 추정하고 확정은 서버 결과로 한다(사유 코드는 위 목록). (4) 미러에는 누가 지었는지가 없다: 철거 가능 여부는 요청해서 `not_owner`를 받아야 안다. 필요하면 행에 필드를 더한다(프로토콜 변경). (5) 서버 충돌은 점 대 선분이고 캐릭터 반지름이 없다: 캡슐이 벽에 반쯤 묻혀 보일 수 있다. (6) 클라이언트 이동 예측을 넣는다면 `StructureGrid.resolve_step`과 미러의 자리 표(`structure_id_at`)로 같은 계산을 할 수 있다. (7) 구조물 정의에는 아직 모델·재질 정보가 없다.

**P3-5(청사진·자재·완공)가 알아야 할 것**: (1) `BuildingSettings.instant_completion`을 끄면 배치가 `blueprint`(체력 0)를 만든다: 자리를 차지하고 아무것도 막지 않으며 문으로 쓸 수 없다(테스트 있음). 완공으로 바꾸는 함수는 아직 없다: 상태를 바꾼 뒤 `_refresh_blocking`을 불러 막는 변 집합을 갱신하고 `structure_changed` 이벤트를 남기면 복제는 이미 된다(행에 `state`가 있다). (2) 완공 순간에는 배치 때 건너뛴 "사람·좀비가 변 가까이에 있는가" 검사를 다시 해야 한다. (3) `inventory_costs`는 배치 때 정의의 `build_costs`를 복사해 둔 것이다. 투입한 자재·진행률 필드는 없다: 더하면 `StructureInstance.to_dict`/`from_dict`와 셀 문서 스키마 버전(`CELL_SCHEMA_VERSION`, `SCHEMA_VERSION`)을 올리고 구버전 문서를 읽는 경로를 넣는다. (4) 배치·철거와 인벤토리 차감을 한 트랜잭션으로 묶어야 한다: 저장 한 번이 월드 전체라서 둘은 항상 같은 세대에 들어간다. (5) 철거 환급 규칙은 정의에 넣기로 돼 있다(docs/04 §5). (6) 메모리에 없는 셀에는 서버 규칙도 지을 수 없다: 시드로 건물을 놓으려면 그 셀을 먼저 로딩해야 한다.

#### 15.4.1 창문 벽, 울타리, 울타리 문, 침대(F-12, f12-window-fence-bed, 2027-01-01)

사용자 결정(`notes/f12-window-fence-bed.md`): 네 조각의 설계와, 플레이어의 근접 공격을 벽이 막는 것("추천대로 하자"). 수치는 임시다(docs/15 §60).

- **몸만 막는 변.** `StructureDefinition.see_through`가 켜진 조각(`window_wall`, `fence`, `fence_gate`)도 막는 변 집합에 들어간다. `BuildingService.is_line_blocked(from, to)`는 같은 집합에서 이 변들만 빼고 선을 따라간다(`StructureGrid.is_step_blocked(…, passing)`). `NavigationService.is_line_blocked`가 이것을 부르므로 좀비와 NPC의 시야, 총, 수류탄, 대화, 좀비의 공격이 모두 창문과 울타리를 통과한다.
- **갈 수 있나와 보이나를 나눴다.** 좀비가 곧장 걸을 수 있는지는 이제 `ServerWorld.resolve_movement`로 묻는다(`ZombieService._is_way_blocked`). 전에는 `is_line_blocked` 하나로 물어서, 그대로 두면 창문 앞에서 벽을 밀고 서 있는다.
- **근접 공격.** 플레이어와 NPC의 근접 공격도 `is_line_blocked`에 막힌다(`CombatService._reaches`, `NpcFighting.nearest_zombie`). 벽, 닫힌 문, 강기슭과 나무의 변 너머는 맞지 않고 창문과 울타리 너머는 맞는다. 막힌 공격은 빗나간 것과 같다(스태미나와 소리는 든다).
- **두 칸짜리 가구.** 침대(`two_tiles`)는 자기 타일과 앞 타일(`tile - SIDE_DIRECTIONS[rotation]`)의 `FURNITURE` 자리를 쓴다. 두 타일 모두 배치 검사(영역, 셀, 점유, 모닥불, 지형)를 받는다. 두 타일 사이의 변에 벽이 있으면 침대를, 침대가 있으면 벽을 놓지 못한다(`cuts_furniture`, `slot_occupied`). 저장 형식은 그대로다: 두 번째 자리는 정의에서 다시 구하고, 구조물은 첫 타일의 셀에 한 번만 저장된다.
- **침대에서 자기.** `SurvivalService.rest_changed`를 `BuildingService.on_rest_changed`가 듣는다. 누운 사람에게서 2.5m(`work_range_m`) 안에 비어 있고 완공됐고 곧장 걸어갈 수 있는 침대가 있으면 그 가운데로 옮긴다. 한 침대에 한 사람이다. 잠이 끝나면(일어나기, 피격, 사망, 접속 종료) 눕기 전 자리로 돌아간다. 그 사이에 벽이 생겨 길이 막혔으면 침대 자리에 선다. 자는 동안 침대가 철거되면 그 자리에서 땅잠으로 이어진다.
- **빨라지는 피로 회복.** `BuildingService`가 `PlayerModifier.FATIGUE_RECOVERY`에 정의의 `rest_recovery`(1.5)를 곱한다. 특성의 배율과 함께 곱해진다.
- **저장하지 않는 것.** 누가 어느 침대에 있는지는 휴식처럼 저장하지 않는다. 클라이언트에도 따로 보내지 않는다: 자는 사람이 침대 가운데에서 0.1m 안에 있으면 침대에 누운 모습으로 그린다(docs/11 §2.33).
- **프로토콜 47 → 48.** 새 구조물 이름 넷과 두 칸짜리 자리를 이전 클라이언트가 모른다. RPC와 행의 모양은 그대로다.

테스트: `tests/unit/window_fence_bed_test.gd`(정의, 자리, 선, 걷기·시야·근접 공격 여덟 경우, 좀비가 돌아오기, 배치 거부, 셀 해제와 복구, 침대에서 자기와 깨기), `window_fence_bed_view_test.gd`(미러, 미리보기, 모델, 문짝, 시야, 누운 자세, 안내 문구).

#### 15.4.2 좀비가 부수기와 수리(F-12, f12-break-repair, 2027-01-01)

사용자 결정(`notes/f12-break-repair.md`): 설계 전체와 두 질문의 추천("그러자"). 수치는 임시다(docs/15 §61).

- **언제 부수나.** 누군가를 쫓는 좀비(`CHASE`)가 대상에게 갈 길이 없을 때만이다. 돌아갈 길이 있으면 아무리 멀어도 돌아간다. 배회, 수색, 소리 조사 중에는 부수지 않는다.
- **길이 없다는 것을 아는 방법.** 좀비 쪽에서 시작한 경로 검색은 주변을 모두 본 뒤에야 길이 없다는 것을 안다(틱 예산으로 13초쯤). 그래서 대상 쪽을 먼저 본다: `NavigationService.is_shut_off(from, to)`가 대상의 타일에서 막는 변을 넘지 않고 퍼져 나가, `closed_room_max_tiles`(900타일, 30m × 30m) 안에서 끝나고 그 안에 좀비가 없으면 막힌 것이다. 결과는 막는 변의 수가 바뀌거나 1초(`replan_timeout_sec`)가 지날 때까지 함께 쓴다. 반대로 갇힌 것이 좀비이면 그 검색이 곧 끝나므로(`bound_hit` 없이 실패) 그 결과를 쓴다.
- **어디를 부수나.** 부술 수 있는 변을 "지나갈 수 있는 변"으로 본 경로(`GridPathSearch.set_door_query`)를 다시 찾고, 그 경로에 있는 조각을 친다. `BuildingService.breakable_at(slot)`: 서 있고 막고 있는 변 가운데 **플레이어가 지은 것**(`placed_by`가 있음)과 **문**이다. 맵에 있는 집의 벽과 창문, 막아 둔 문, 강기슭, 나무는 부서지지 않는다. 가구와 바닥은 변이 아니라서 치지 않는다.
- **한 번의 타격.** 조각에서 0.5m(`BREAK_STAND_OFF_M`) 떨어져 서서 `attack_windup_sec` 뒤부터 `attack_cooldown_sec`(1.5초)마다 `structure_damage`(5)를 깎는다. 여러 마리면 그만큼 빨라진다. 한 마리가 부수는 시간은 울타리와 울타리 문 18초, 문 30초, 창문 벽 45초, 벽 60초다.
- **소리.** 칠 때마다 `NoiseService`에 크기 15(`structure_hit_loudness`)를 낸다. 쫓고 있지 않은 좀비는 그 소리로 모인다. 이미 쫓고 있는 좀비는 다른 좀비가 내는 소리를 듣지 않는다. 이 규칙이 없으면 옆 좀비의 소리에 추격을 놓친다.
- **`BuildingService.damage_structure(world, structure_id, amount, source_id)`.** 상태가 `damaged`가 되고 이벤트는 `structure_changed {cause: "damaged"}`다. 체력이 0이 되면 `structure_removed {cause: "destroyed", refund: {}}`로 사라지고 재료는 나오지 않는다. 손상된 조각도 온전한 조각과 똑같이 막는다.
- **수리.** 작업 요청(`try_set_work`)을 `damaged`인 조각에도 받는다. 거리, 사람 수, 멈추는 까닭은 짓기와 같다. 누구나 고칠 수 있다(맵에 있는 집의 문도). 체력 0에서 끝까지 고치는 데 `build_work_sec`만큼 걸리고, 둘이 고치면 두 배 빠르다.
- **수리 재료.** `StructureDefinition.repair_costs(share)`: 종류마다 지을 때 드는 수 × 되살린 비율 × `REPAIR_COST_SHARE`(0.5)를 올림하고 적어도 1이다. 소지품에서 바로 가져간다(자재 넣기 없음). 작업한 만큼 내므로, 도중에 멈추면 거기까지 고쳐져 있다. 다시 시작하면 종류마다 1부터 다시 낸다. 건축 레벨이 높으면 지을 때처럼 줄고, 수리로 건축 경험치는 오르지 않는다. 재료가 떨어지면 `materials_missing`으로 멈춘다.
- **저장.** 형식은 그대로다(`damaged`와 체력은 전부터 저장됐다). 맵에 있는 집의 부서진 문은 다시 불러와도 생기지 않는다.
- **프로토콜 48 → 49.** 좀비 이벤트 `zombie_hit_structure`가 생겼다. RPC와 행의 모양은 그대로다.
- **비용(2027-01-01, 이 PC, 헤드리스).** 대상 쪽을 살피는 한 번: 5m × 5m 방 0.1ms, 10m × 10m 0.25ms, 20m × 20m 1ms, 30m × 30m 1.8ms(가장 나쁜 값 2.9ms). 함께 쓰는 결과를 읽는 것은 0.004ms다.

알려진 한계: 900타일보다 넓은 울타리 안은 열린 땅으로 본다. 그 안의 플레이어를 쫓는 좀비는 울타리 앞에 서 있기만 한다(BR-04).

테스트: `tests/unit/break_and_repair_test.gd`(타격, 부술 수 있는 것, 막힌 방, 약속한 시간, 다섯 마리, 돌아가기, 집의 문, 문에 기댄 사람, 갇힌 좀비, 멈추는 때, 소리, 수리의 시간·재료·사람 수·레벨, 저장), `break_and_repair_view_test.gd`(메시지, 소리, 안내, 손상 표시, 가까운 문), `ground_transfer_view_test.gd`의 끝(실제 접속 화면에서 E로 문 열기와 타격).

#### 15.4.3 건축 메뉴와 바리케이드(F-12, f12-build-menu, 2027-01-01)

사용자 결정(`notes/f12-build-menu.md`): 숫자 키는 그대로 두고 새 조각만 메뉴에 넣는다. 바리케이드를 같은 티켓에 넣는다. 수치는 임시다(docs/15 §62).

- **바리케이드(`barricade`).** 새 규칙은 없다. 울타리처럼 몸만 막는 변(`blocks_movement`, `see_through`)이고 체력이 300이다. 좀비가 부수기와 수리는 §15.4.2 그대로다. 맵에 있는 집의 문이 부서지면 그 변이 비므로 거기에도 놓을 수 있다.
- **프로토콜 49 → 50.** 이전 클라이언트는 이 구조물의 이름을 모른다. RPC와 행의 모양, 저장 형식은 그대로다.
- **`BuildPresentation`.** 숫자 키가 있는 조각은 `PIECE_ACTIONS` 표 하나에 있다. `pieces()`는 플레이어가 지을 수 있는 것 전부(키가 있는 것 먼저), `key_of(id)`는 지금 지정된 키, `select(id)`는 손에 들기다. 새 조각은 `.tres`에 `player_buildable`(기본값)과 `description`을 쓰면 메뉴에 나온다.
- **`ListWindow`.** 제작 창에서 두 창이 함께 쓰는 부분(틀, 목록 줄, 도는 모델, 재료 줄, Tab·Esc, 입력 막기)을 떼어 냈다. `CraftingWindow`와 `BuildWindow`가 이것을 잇는다. 둘 다 Tab으로 열리고, `may_open`이 건축 모드인지 보고 하나만 열리게 한다.
- **`BuildWindow`.** 서버로 아무것도 보내지 않는다. 고르면 `select()`를 부르고 닫힌다. 재료는 청사진을 놓은 뒤에 넣으므로 모자라도 고를 수 있다. 버티는 시간은 `max_health`와 `ZombieSettings`에서 계산한다.
- **창이 닫히는 때.** `ClientView._close_list_windows()`: 다쳤을 때와 죽었을 때 둘 다 닫는다.

테스트: `tests/unit/build_window_test.gd`(목록, 키, 설명, 재료, 고르기, 두 번 누르기), `tests/integration/build_menu_view_test.gd`(실제 접속 화면에서 Tab, 마우스로 고르고 놓기, 다치면 닫히기), `break_and_repair_test.gd`(바리케이드 90초, 부서진 문 자리 막기), `window_fence_bed_test.gd`(몸만 막기).

### 15.5 건축 흐름: 청사진·자재·작업·완공(P3-5, docs/00 ADR-025, system id `building`, 모듈 `StructureNet`)

서버·네트워크·클라이언트 미러까지다. 청사진을 화면에 그리는 것과 건축 모드 입력은 P3-4b다. 보관 상자는 P3-3으로 옮겼다(docs/13 §15). **프로토콜 변경 있음**: RPC 넷이 새로 생기고 구조물 행과 접속 조각의 형식이 바뀌었다. `BuildInfo.PROTOCOL_VERSION` 13 → **14**(13은 먼저 병합된 P3-2의 셀 기반 복제 범위다, §15.2). 13 이하의 클라이언트는 접속 단계에서 거부된다.

**정의와 설정**

| 구성 요소 | 계약 |
|---|---|
| `StructureDefinition` | 필드 셋이 늘었다. `build_work_sec`(조작 배율 1인 한 사람이 처음부터 완공까지 걸리는 행동 시간, 0보다 커야 한다), `cancel_refund_percent`·`demolish_refund_percent`(0~100 정수: 짓는 중 취소 / 완공 후 철거 때 **투입된 자재** 중 돌려주는 비율). `build_costs`는 이제 실제 요구량이다(종류 최대 `MAX_COST_KINDS` 8, 종류당 수량 1~`MAX_COST_QUANTITY` 10000). `refund_of(delivered, percent)`: 종류별로 `수량 × 비율 ÷ 100`을 정수로 내림, 0이 되는 종류는 뺀다(100이면 정확히 투입한 만큼). 개발용 정의: `dev_floor` 목재 2·4초, `dev_wall` 목재 4·못 2·8초, `dev_door` 목재 3·못 2·6초, 셋 다 취소 100%·철거 50% |
| 아이템 정의 | `dev_wood`(묶음 20), `dev_nails`(묶음 50). 사용 효과가 없는 일반 아이템이다. 새 월드 시드(`data/tuning/dev_world_seed.tres`)에 목재 20개 묶음 둘과 못 30개가 스폰 지점 근처에 놓인다 |
| `BuildingSettings` | `instant_completion` 기본값이 **false**가 됐다(스크립트 기본값과 `.tres` 모두). 새 값: `deliver_range_m`(2.5), `work_range_m`(2.5), `max_workers_per_structure`(4), `progress_event_step`(0.05: 진행률 이벤트를 남기는 간격), `completion_retry_interval_sec`(0.25: 완공 대기 중인 조각을 다시 보는 주기, 행동 시간) |
| `StructureNetSettings` | 새 값: 배달 빈도(8/s·버스트 16), 작업 빈도(4/s·버스트 8), `persist_on_delivery`(false), `persist_on_completion`(true). 취소는 철거의 빈도 버킷을 같이 쓴다 |

**런타임 모델(`StructureInstance`)**: `construction_progress`(0~1)와 `delivered_materials`(`{아이템 정의 ID: 수량}`)가 늘었다. `inventory_costs`는 "필요한 자재"다. 도우미: `is_under_construction()`(blueprint 또는 constructing), `missing_materials()`, `missing_units(id)`, `material_share()`(투입 단위 수 ÷ 필요 단위 수, 종류 구분 없음, 필요 자재가 없으면 1). 불변식: blueprint는 진행률 0, constructing은 0 초과, 서 있는 조각은 1, 짓는 중의 진행률 ≤ `material_share()`. 서 있는 조각의 `delivered_materials`는 `inventory_costs`보다 적을 수 있다(즉시 완공 스위치나 서버 규칙으로 완공된 조각: 낸 것이 없으니 돌려받을 것도 없다).

**`BuildingService`의 새 요청**(모두 `ActionResult`, 거부되면 아무것도 바뀌지 않는다)

| 요청 | 검사 순서(먼저 걸린 것이 사유) | 성공 이벤트 |
|---|---|---|
| `try_deliver(world, player_id, structure_id, item_instance_id = "", quantity = 0)` | `not_online` → `player_dead`/`player_resting` → `unknown_structure` → `structure_not_under_construction` → `too_far`(서버 위치, `deliver_range_m`) → `materials_complete`(모자란 자재 없음) → 아이템: `item_not_in_inventory`(없는 ID, 바닥의 아이템, 남의 아이템을 한 사유로: ID를 떠볼 수 없게) → `bad_quantity`(0 미만, 묶음보다 많음) → `material_not_needed`(그 종류는 필요 없거나 이미 다 참). `item_instance_id`가 `""`이면 들고 있는 묶음 가운데 필요한 종류를 칸 순서대로 쓴다(`quantity`는 0이어야 하고, 쓸 것이 없으면 `no_materials_carried`) | `structure_changed` `{cause: "materials", delivered_now: {종류: 가져간 수량}}` |
| `try_set_work(world, player_id, structure_id, working)` | 시작: `not_online` → 행동 차단 → `unknown_structure` → `structure_not_under_construction`(손상된 조각은 통과한다: 수리, §15.4.2) → `too_far`(`work_range_m`) → `already_working` → `blocked_by_entity`(진행률 100%로 자리가 비기를 기다리는 조각) → `materials_missing`(진행률이 이미 자재 비율에 닿음) → `too_many_workers`. 다른 조각에서 일하던 플레이어는 그 작업을 멈추고 옮긴다(`switched`). 중지: `not_online` → `not_working`(**그 조각에서** 일하고 있지 않음). 요청은 토글이 아니라 원하는 상태다 | `structure_work_started` / `structure_work_stopped {reason: "stopped"}` |
| `try_cancel(world, player_id, structure_id)` | `not_online` → 행동 차단 → `unknown_structure` → `structure_not_under_construction` → `not_owner` → `too_far`(`demolish_range_m`) → `refund_failed` | `structure_removed {cause: "cancelled", refund, refund_item_instance_ids}` |
| `try_demolish`(P3-4a, 바뀜) | `unknown_structure` 다음에 `structure_under_construction`이 들어갔다: 짓는 중인 조각은 철거가 아니라 취소한다. 환급이 붙었다 | `structure_removed {cause: "demolished", refund, ...}` |

- `quantity` 0(`AS_MUCH_AS_NEEDED`)은 "모자란 만큼", `""`(`ANY_CARRIED_ITEM`)은 "들고 있는 것 아무거나"다. 어느 경우에도 **모자란 수량보다 많이 가져가지 않는다.**
- 자재를 넣어도 상태는 `blueprint` 그대로다. 첫 작업 틱에 `constructing`이 된다.
- 취소와 철거를 다른 의도로 나눈 이유: 한 박자 늦은 클라이언트가 "청사진 취소"를 보냈는데 그 사이 완공됐다면 완공된 벽을 반값에 허물게 된다. 문 요청이 토글이 아닌 것과 같은 이유다.
- 서버 규칙(행위자·사거리 없음): `complete_structure(world, structure_id)`(자재·작업과 무관하게 완공, 전부 또는 전무: 변에 누가 있으면 `blocked_by_entity`로 거부하고 그대로 둔다. 건물 시드와 테스트용), `remove_structure(world, structure_id, refund_percent = 0)`, `stop_work(player_id, reason)`.
- 조회: `work_of(player_id)`, `workers_of(structure_id)`(복사본), `worker_rows()`(`[[player_id, structure_id, food], ...]`, 시작한 순서. `food`는 §15.5.1), `worker_count()`, `awaiting_clearance_count()`.

**작업(`step`)**: `BuildingService`에 `step()`이 생겼다. 행동 시간만 쓴다(`action_delta`, ADR-006: 달력 배율이 1이든 24든 같은 속도이고, 접속자가 없어 시계가 멈추면 아무것도 진행하지 않는다).

- 틱마다, 작업자가 있는 조각마다: 작업자 각각이 계속 일할 수 있는지 본다(월드에 있음 → `player_action_block_reason`이 비어 있음 → 서버 위치가 `work_range_m` 안). 안 되면 그 사유로 그 작업자만 멈춘다. 남은 작업자의 `action_delta × handling_multiplier`(`SurvivalService`, 생존 시스템이 없으면 1)를 더해 `build_work_sec`로 나눈 만큼 진행률을 올린다.
- 진행률은 `material_share()`에서 잘린다. 거기에 닿았는데 100%가 아니면 그 조각의 작업자 전원이 `materials_missing`으로 멈춘다(자재가 들어와도 저절로 다시 시작하지 않는다: 작업 의도를 다시 보내야 한다).
- 100%가 되면 작업자 전원이 `work_finished`로 멈추고 완공을 시도한다.
- 작업자가 멈추는 사유(`structure_work_stopped.reason`): `stopped`(요청), `switched`(다른 조각으로), `too_far`, `player_dead`, `player_resting`, `not_online`(접속 종료: `on_player_offline`에서 즉시), `materials_missing`, `work_finished`, `structure_removed`(취소·철거), `structure_unloaded`(셀 해제), 서버 규칙이 준 사유. 새 캐릭터가 시작돼도 멈춘다(`on_character_started`).
- 작업 중인 플레이어는 움직이거나 다른 행동을 해도 된다(사거리 안에 있는 한 계속 일한다). 엎드린 채로도 일한다. 한 플레이어는 한 번에 한 조각에서만 일한다.
- 진행률 이벤트(`structure_changed {cause: "progress"}`)는 틱마다 남기지 않는다: `constructing`이 된 틱, 마지막으로 남긴 값에서 `progress_event_step` 이상 올랐을 때, 자재가 떨어져 멈출 때, **마지막 작업자가 떠날 때**(그 순간의 정확한 값), 100%인데 완공을 기다리게 될 때. 완공은 `cause: "completed"`로 그 틱에 남긴다.

**완공**: 상태 `completed`, 진행률 1, 체력 = 정의의 `max_health`, 막는 변 집합 갱신. 막는 조각(벽, 닫힌 채로 시작하는 문)은 그 변에서 `blocker_clearance_m` 안에 살아 있는 플레이어나 살아 있는 좀비가 있으면 완공하지 않는다: `constructing`·진행률 1인 채로 남고(`awaiting_clearance_count`), `completion_retry_interval_sec`마다 다시 보아 자리가 비면 저절로 완공된다. 그동안 그 조각에는 작업을 시작할 수 없고(`blocked_by_entity`) 아무것도 막지 않는다. 셀이 내려갔다 올라오거나 서버가 재시작해도 기다리는 상태는 이어진다(저장된 "짓는 중·진행률 1"에서 다시 만든다). 바닥처럼 막지 않는 조각은 기다리지 않는다.

**환급**: `StructureDefinition.refund_of(delivered_materials, percent)`만큼을 `InventoryService.place_world_items`로 **그 조각의 자리 이름이 된 타일의 중심**(`StructureGrid.slot_home`: 항상 그 조각의 셀 안)에 놓는다. 종류마다 `max_stack`을 넘지 않게 여러 묶음으로 나눈다. 환급을 먼저 만들고 그다음에 조각을 없앤다: 환급이 실패하면(`refund_failed`) 아무것도 바뀌지 않는다. 환급된 아이템은 보통의 월드 아이템이다: 셀 색인에 들어가고, 누구나 주울 수 있고, 셀과 함께 저장된다.

**인벤토리 트랜잭션 둘**(티켓 밖의 구조 변경, `InventoryService`):

- `take_items(inventory_id, takes) -> ActionResult`: `takes`는 `[{item_instance_id, quantity}]`. 한 인벤토리의 여러 묶음에서 단위를 한 번에 뺀다(전부 또는 전무). 비워진 묶음은 삭제되고 ID가 은퇴한다. 이벤트 `items_taken {inventory_id, taken: [{item_instance_id, definition_id, quantity, remaining_quantity}]}`. 빠진 단위는 더는 아이템이 아니다: 부른 쪽이 수량을 기억한다. `InventoryNetModule`이 그 인벤토리의 주인에게 알리되(`_replicate_taken`) **저장은 예약하지 않는다**: 언제 저장할지는 부른 쪽이 정한다.
- `place_world_items(quantities, cell_id, position) -> ActionResult`: 인벤토리에서 나오지 않은 새 아이템을 월드에 놓는다(`{정의 ID: 수량}`, 정의 ID 순, 묶음 크기대로 나눔, 전부 또는 전무). 이벤트는 `items_dropped`이고 `inventory_id`가 `""`이며 `placed: [{item_instance_id, definition_id, quantity}]`가 더 붙는다. 그래서 `InventoryNetModule`이 수정 없이 내려놓은 아이템과 똑같이, 그 셀에 관심 있는 접속자에게 알린다(§15.2).
- 두 트랜잭션 모두 `transaction_committed`로 나가므로 `TradeService`의 제안 재조정(§14.30)이 불린다. 거래 중에 제안에 올린 묶음을 청사진에 넣는 경우는 시험하지 않았다(docs/15 §15.5).

**월드 셀과 저장 배치**: 문서 스키마 2(`SCHEMA_VERSION`, `CELL_SCHEMA_VERSION`), 구조물 문서의 새 필드는 docs/14 §3. 스키마 1(`SCHEMA_VERSION_P3_4A`) 문서는 읽을 때 올린다. 복구 검증에 "상태·진행률·자재가 서로 맞는가"가 더해졌다(틀리면 그 문서 전체를 거부). 셀이 내려갈 때 그 셀의 조각에서 일하던 작업자는 멈춘다(실제로는 그 전에 `too_far`로 멈춘다: 작업 사거리 2.5m, 셀 해제는 플레이어에게서 먼 셀). 누가 일하는지는 어디에도 저장하지 않는다.

**저장 시점과 서버가 죽었을 때**(docs/00 ADR-025)

| 일 | 저장 |
|---|---|
| 배치, 취소, 철거 | 승인 즉시(`persist_on_place_and_demolish`). 환급이 있으면 `InventoryNetModule`이 예약한 저장을 당겨 써서 한 번만 쓴다 |
| 완공 | 그 틱의 끝에 한 번(`persist_on_completion`) |
| 자재 배달 | 따로 저장하지 않는다(`persist_on_delivery` 기본 false) |
| 작업 시작·중지, 진행률 | 저장하지 않는다(설정도 없다) |

- 저장 한 번은 월드 전체 한 세대다(world_state, 플레이어 전원, 메모리에 있는 셀 전부). 배달은 한 호출 안에서 인벤토리와 구조물을 같이 바꾸고 그 사이에 저장이 끼어들 수 없으므로, **어떤 세대에도 자재가 두 곳에 다 있거나 어느 쪽에도 없는 일이 없다.**
- 저장 사이에 서버가 죽으면: 그 사이의 배달은 없던 일이 되고(자재는 인벤토리에 있다), 그 사이의 진행률은 사라지고, 그 사이에 시작된 완공 대기는 "100%가 되기 전"으로 돌아간다. 배치·취소·철거·완공 자체는 저장된 뒤라 남는다.
- 환급된 자재는 "아이템 내려놓기"와 같은 이벤트라서 `InventoryNetModule`이 그 틱의 끝에 저장한다. `persist_on_place_and_demolish`를 꺼도 환급이 있는 취소·철거는 저장된다.

**네트워크(`StructureNetModule`)**: 전부 채널 0(`CHANNEL_RELIABLE`), reliable ordered(§15.4와 같은 이유).

| 방향 | RPC | 내용 |
|---|---|---|
| C→S | `_rpc_request_deliver(request_id:int, structure_id:String, item_instance_id:String, quantity:int)` | 자재 배달 의도. `item_instance_id` `""` = 들고 있는 것 중 필요한 것 전부, `quantity` 0 = 모자란 만큼 |
| C→S | `_rpc_request_work(request_id:int, structure_id:String, working:bool)` | 그 조각에서 일하겠다(true) / 그만두겠다(false) |
| C→S | `_rpc_request_cancel(request_id:int, structure_id:String)` | 짓는 중인 조각 취소 |
| S→관심 셀의 접속자 | `_rpc_work_changed(player_id:String, structure_id:String, working:bool, reason:String, food:String)` | 누가 어느 조각에서 일하기 시작했다 / 멈췄다. `reason`은 시작일 때만 `""`. `food`는 불 위의 날음식(§15.5.1), 그 밖에는 `""` |
| S→요청자 | `_rpc_structure_result`(P3-4a 그대로) | 새 의도 셋의 답도 이것으로 간다. `structure_id`는 승인일 때 그 조각 |
| S→관심 셀의 접속자 | `_rpc_structure_rows`(**형식 바뀜**) | 행이 값 11개가 됐다. `_rpc_structures_removed`도 받는 사람이 같다(아래 "복제 범위") |

- 행: `[structure_id, definition_id, x, z, rotation, state, door_open, health_fraction, progress:float, delivered:Dictionary, required:Dictionary]`. `required`는 `{아이템 정의 ID: 수량 1~10000}`(최대 8종류), `delivered`는 그 일부(같은 키 또는 더 적은 키, 수량은 `required` 이하).
- 접속 조각: `{schema_version: 2, structures: [행, ...], workers: [[player_id, structure_id], ...]}`. 작업자는 조각에 든 구조물만 가리킨다.
- 의도 검증: §15.4의 순서 그대로이고 모양 검사에 `bad_item_id`(아이템 ID 64자 초과), `bad_quantity`(0 미만 또는 10000 초과: 64비트 수로 비교한 뒤에 규칙에 넘긴다)가 더해졌다. 빈도는 배달·작업이 각자의 버킷, 취소는 철거 버킷이다.
- 진행률은 틱마다 보내지 않는다: `BuildingService`가 남긴 이벤트 하나가 행 하나다(위 "작업"의 진행률 이벤트 규칙). 완공과 상태 변화는 그 틱에 간다. 작업자가 남아 있는 동안 미러의 진행률은 최대 한 단계(5%)만큼 서버보다 뒤처질 수 있고, 마지막 작업자가 멈추면 정확한 값이 간다.
- 자재를 넣은 플레이어의 인벤토리: `InventoryNetModule`이 `items_taken` 트랜잭션을 **그 인벤토리의 주인에게만** 기존 메시지(`_rpc_inventory_item_changed`, `_rpc_inventory_items_removed`)로 복제한다. 다른 접속자는 남의 인벤토리에 대해 아무것도 받지 않는다(구조물 행의 `delivered`만 본다). 순서는 인벤토리 변화 → 구조물 행 → 요청 결과다. (처음에는 `StructureNetModule`이 이 두 메시지를 이름으로 불렀다. main 위로 옮기면서 `InventoryNetModule`에 분기 하나와 함수 하나를 넣고 그 우회를 없앴다: docs/15 P3-142.)
- 환급된 아이템: `InventoryNetModule`이 기존 `_rpc_world_items_added`로, **그 셀에 관심 있는 접속자에게만** 보낸다(§15.2의 내려놓기와 같은 경로. 이 모듈은 아무것도 하지 않는다). 멀리 있는 접속자는 받지 않고, 걸어 들어오면 그 셀의 다른 아이템과 함께 받는다.
- 셀이 내려갈 때: 관심 모듈이 먼저 그 셀을 모두에게서 빼므로(아래 "복제 범위"의 셀 잃음) 제거 묶음 하나만 간다. 서버가 `release_cell`에서 멈추게 한 작업자의 중지(`structure_unloaded`)는 아무에게도 가지 않고, 미러가 제거된 조각의 작업자를 함께 뺀다(docs/15 P3-059. 처음에는 중지를 먼저 보내고 제거를 보냈다).
- 진단 값(서버): `sent_row_count`, `sent_removal_count`, `sent_work_change_count`, `sent_message_count`(행·제거·작업 변화 메시지 수). 받는 접속자마다 한 번씩 센다(docs/15 P3-060, 처음에는 메시지당 한 번), `hidden_structure_request_count`(아래). 클라이언트: `received_message_count`, `received_row_count`, `received_removal_count`, `received_work_change_count`(복제 메시지만, 자기 요청의 결과는 빼고).

**복제 범위**(§15.2의 관심 셀, docs/15 P3-056 해소, P3-057~P3-060): §15.4의 "모든 접속자"가 "그 구조물의 셀에 관심 있는 접속자"로 바뀌었다. §15.2 끝의 순서를 그대로 따랐다. 메시지 형식은 바뀌지 않았다(`PROTOCOL_VERSION` 14 그대로).

- 접속 조각: 접속자의 관심 셀(`network.is_cell_of_interest(peer_of_player(player_id), cell_id)`)에 있는 구조물과, 그 구조물에서 일하는 작업자만. 캐릭터가 없는 접속자는 관심 셀이 없으므로 빈 조각을 받는다. 조각을 만들기 전에 남은 이벤트를 보내되 접속하는 접속자에게는 보내지 않는다(조각에 결과가 들어 있다).
- 셀 얻음(`network.cell_interest.cell_gained`: 걸어 들어감, 월드 진입, 셀이 메모리에 들어옴): 그 셀의 구조물 행 묶음(`rows_per_message`씩)과 작업자마다 `_rpc_work_changed(…, true, "")`. 셀 잃음(`cell_lost`: 걸어 나감, 셀이 메모리에서 나감): 그 셀의 구조물 ID 묶음(`removals_per_message`씩). 미러가 그 작업자를 함께 뺀다. 어느 쪽도 `BuildingService` 이벤트가 아니다(지어지거나 철거된 것이 없다). 이 모듈은 셀 서비스의 `cell_loaded`/`cell_unloading`을 더 이상 직접 듣지 않는다.
- 배치·변경·제거·진행률 행과 작업 변화: 이벤트의 `cell_id`에 대해 `network.peers_interested_in(cell_id)`에게만. 접속자마다 자기 순서대로 묶어 보낸다(연속된 행은 행 메시지, 연속된 제거는 제거 메시지, 작업 변화는 하나씩). 접속자가 셀을 얻거나 잃는 순간 아직 보내지 않은 그 셀의 이벤트는 먼저 정리한다: 얻는 접속자에게는 보내지 않고(셀 전체를 지금 상태로 받는다), 잃는 접속자에게는 보낸 뒤 제거한다. 그래서 미러는 받은 적 없는 구조물의 제거나 작업 중지를 받지 않고, 떠나 있는 동안 제거된 구조물을 붙들고 있지도 않는다.
- 불변식: **미러의 구조물 = 지금 관심 셀에 있는 구조물**, 미러의 작업자 = 그 구조물의 작업자. 요청자는 자기 요청의 결과(`_rpc_structure_result`)를 관심 셀과 무관하게 항상 받는다. 관심 모듈이 없는 조립에서는 전처럼 모든 접속자가 모든 것을 받는다(경고 로그 하나).
- 관심 셀 밖 구조물에 대한 요청(docs/15 P3-058): 철거·문·배달·작업 시작·취소가 요청자의 관심 셀 밖 구조물을 가리키면 규칙에 빈 ID(없는 구조물)를 넘긴다. 그래서 답은 지어낸 ID와 같다(`unknown_structure`, 또는 요청자 자신의 상태 사유 `player_dead`·`player_resting`·`not_online`). 구조물에는 아무 일도 없고 `hidden_structure_request_count`가 하나 는다. 작업 중지 요청은 거르지 않는다(거부 사유가 구조물을 드러내지 않는다). 배치 요청은 구조물을 가리키지 않고, 그 거부 사유는 배치 사거리 안(관심 셀 안)의 자리에 관한 것이다.
- 서버의 이동 차단(`is_edge_blocked`, `resolve_movement`)은 서버 메모리의 구조물 전부로 하고 미러와 무관하다. 관심 반경(기본 2칸, 최소 100m)이 배치·철거 4m, 문·배달·작업 2.5m보다 훨씬 넓어서 플레이어가 닿거나 부딪칠 수 있는 구조물은 항상 미러에 있다.

**정보 공개**(ADR-009): 그 구조물의 셀에 관심 있는 접속자 모두가 받는 것은(위 "복제 범위") 상태, 진행률, 투입된 자재와 필요한 자재, 누가 그 조각에서 일하는지와 왜 멈췄는지다. 보내지 않는 것은 누가 배치했는지(P3-4a 그대로), 누가 무엇을 얼마나 넣었는지, 남의 인벤토리다.

**클라이언트 미러(`ClientStructureState`)**: 항목에 `progress`, `delivered`, `required`가 늘었다. `workers`(`player_id -> structure_id`), `work_of(player_id)`, `workers_of(structure_id)`, 시그널 `work_changed(player_id, structure_id, working, reason)`, `apply_work_change(...)`. 검증: 진행률 0~1의 유한한 float, 자재 사전의 키·값·개수·`delivered ⊆ required`, 작업 변화의 ID 형식과 "시작이면 사유 없음"·"시작은 미러에 있는 구조물에만". 미러에 없는 작업자에 대한 중지는 오류가 아니다(`unknown_work_stop_count`). 구조물이 제거되면 그 작업자도 미러에서 빠진다(`reason: "structure_removed"`). 클라이언트 API: `request_deliver(structure_id, item_instance_id = "", quantity = 0)`, `request_work(structure_id, working)`, `request_cancel(structure_id)`(요청 번호를 돌려준다. 답은 `structure_result`).

**테스트**: `tests/unit/building_construction_test.gd`(정의의 비용·작업량·환급 검증, 개발용 정의와 새 월드의 자재, 청사진, 배달: 필요한 만큼만·한 번에 전부·거부 사유 전부·여러 사람, 진행률 상한, 행동 시간·조작 배율·작업자 합산, 작업 거부 사유, 작업이 멈추는 모든 사유, 여러 작업자가 한 틱에 멈춤, 상태 전이와 이벤트 수, 변에 누가 서 있을 때의 완공, 취소·철거 환급과 수량 보존, 즉시 완공 스위치, 서버 규칙), `building_construction_save_test.gd`(새 필드의 저장 형식, P3-4a 문서 올리기, 짓는 중에 셀 해제 → 재로딩, 월드 문서 왕복, 복구 검증), `structure_construction_state_test.gd`(미러 검증), `construction_measure_test.gd`(측정값 출력), `tests/integration/construction_net_test.gd`(한 사람이 놓고 다른 사람이 자재를 넣고 둘이 지어 두 미러가 같은 벽을 봄, 위조 요청, 빈도 제한, 늦은 접속, 짓는 중 셀 해제·재로딩, 실제 파일로 저장 → 재시작 → 복구와 "지금 죽으면 디스크에 남는 것", 환급 아이템이 클라이언트에 나타남), `tests/integration/structure_interest_net_test.gd`(복제 범위: 500m 맵의 클라이언트 셋, 멀리 있는 클라이언트는 구조물·작업자를 받지 않고 걸어 들어오면 반쯤 지은 벽·작업 중인 벽·열린 문과 작업자를 지금 상태로 받고 걸어 나가면 잃음, 함께 선 셋의 일치, 늦은 접속자의 거른 접속 조각, 관심 셀 밖 구조물에 대한 조작된 요청이 없는 ID와 같은 답, 캐릭터 없는 접속자). 지원 코드: `tests/framework/construction_test_kit.gd`(테스트 전용 자재·구조물 정의: 개발용 수치를 조정해도 테스트 기대값이 바뀌지 않게).

**P3-4b(클라이언트 표시·건축 모드 입력)가 알아야 할 것**

1. 청사진·짓는 중·완공은 미러 항목의 `state`로 구분한다. 진행 표시줄은 `progress`, 자재 표시는 `required`와 `delivered`(모자란 것 = 차이), "자재 대기 중"은 `state`가 `blueprint`/`constructing`이고 `progress`가 `delivered` 합 ÷ `required` 합과 같을 때, "누가 서 있어서 완공 대기 중"은 `constructing`인데 `progress`가 1일 때다. 값이 바뀌면 `structure_changed(id)`가 온다.
2. 진행률은 5% 단계로 온다(작업자가 없으면 정확한 값). 부드럽게 보이려면 화면에서 보간한다.
3. 보낼 것: 자재 넣기는 `request_deliver(id)` 하나면 된다(들고 있는 것 중 필요한 것을 서버가 고른다). 묶음을 골라 넣으려면 `request_deliver(id, item_instance_id, quantity)`. 작업은 `request_work(id, true)` 한 번이고 서버가 멈출 때까지 이어진다(키를 누르고 있을 필요가 없다. 누르고 있는 동안만 일하게 하려면 뗄 때 `request_work(id, false)`를 보낸다). 취소는 `request_cancel(id)`, 완공된 조각은 `request_demolish(id)`: 서로 바꿔 보내면 `structure_not_under_construction`/`structure_under_construction`으로 거부된다.
4. 내 작업 상태는 `client_state.work_of(내 player_id)`와 `work_changed`로 안다. 멈춘 사유(`reason`)를 HUD에 보여 줄 수 있다. 다른 플레이어의 작업 모션도 같은 정보로 그린다.
5. 내 인벤토리는 평소대로 `NetworkService.client_state.inventory`가 갱신된다(`InventoryNetModule.inventory_item_changed`/`inventory_items_removed`). 환급된 자재는 `world_items`에 나타난다(P2-T15의 바닥 아이템 표시가 그대로 그린다).
6. 미러에는 여전히 누가 놓았는지가 없다: 취소·철거가 되는지는 요청해서 `not_owner`를 받아야 안다(§15.4와 같다).
7. 사거리는 서버 값이다(자재·작업 2.5m, 취소·철거 4m). 클라이언트 표시는 `CompositionConfig.building`의 같은 리소스에서 읽으면 된다. 기준점은 §15.4의 `slot_anchor`다.
8. 개발용 정의에는 아직 모델·재질이 없다(§15.4와 같다). 청사진을 반투명으로 그리는 것 등은 표시 쪽이 정한다.

#### 15.5.1 타는 구조물: 장작과 요리(campfire-cook, 2026-12-27)

모닥불 하나를 위한 규칙이지만 정의 데이터로 켠다. 새 RPC와 새 키는 없다. `request_deliver`와 `request_work`를 완공된 불에도 쓴다. 임시 수치는 docs/15 §52. `BuildInfo.PROTOCOL_VERSION` 37 → **38**(구조물 행의 열두 번째 값 `fuel`, 접속 조각 스키마 3).

**정의**

| 구성 요소 | 계약 |
|---|---|
| `StructureDefinition` | `fuel_item_id`(`""` = 타지 않는 조각), `fuel_capacity`(최대 개수), `fuel_unit_sec`(하나가 타는 월드 시간, 초). `burns()`가 참이면 타는 조각이다 |
| `ItemDefinition` | `cooked_item_id`(한 개를 구우면 되는 것, `""` = 못 굽는다), `cook_sec`(행동 시간, 초). `can_be_cooked()` |

**상태.** `StructureInstance.burns_until_sec`(정수 월드 시각, 0 = 꺼짐) 하나다. 남은 장작은 `BuildingService.fuel_units()`가 월드 시계에서 계산한다(타기 시작한 하나도 센다). 그래서 셀이 내려가 있는 동안에도, 서버가 저장하고 다시 켜진 뒤에도 월드 시계만큼 정확히 탄다. 저장 형식은 docs/14.

**장작 넣기**(`try_deliver`, 서 있는 불일 때): 수량을 말하지 않으면 하나, 말하면 들어가는 만큼 넣는다. 가득 차면 `fire_full`. 거리·아이템 검사와 순서는 §15.5와 같다. 넣은 장작은 돌려받지 못한다. 완공되면 지을 때 쓴 목재가 첫 장작이 된다. 철거 환급(지은 목재의 절반)은 그대로다.

**꺼짐.** 매 틱 타는 불만 본다(`_burning`). 장작 수가 바뀔 때만 `structure_changed`(`cause: "fuel"`)를 낸다. 0이 되면 굽던 사람을 `fire_out`으로 멈춘다.

**요리**(`try_set_work(.., true)`, 타는 불일 때): 거부 사유가 둘 는다: `fire_out`, `nothing_to_cook`. 한 사람이 든 날음식을 묶음 차례대로 하나씩, 같은 종류를 끝낸 뒤 다음 종류를 굽는다. 하나가 `cook_sec`에 이르면 날것 하나가 없어지고 구운 것 하나가 그 사람 인벤토리에 들어간다. 칸이 없으면 발밑에 놓인다. 작업자가 멈추는 사유에 더해 `fire_out`과 `cooking_finished`(구울 것이 없음)로 멈춘다. 덜 구운 것은 날것 그대로 남고, 굽던 시간은 저장하지 않는다. 동시에 굽는 사람은 `max_workers_per_structure`(4)까지다.

구운 것은 임시 분리 인벤토리(§15.3의 `create_detached_inventory`)에서 만들어 `transfer_item`으로 옮긴다. 바닥에 놓았다가 `try_pickup`으로 줍게 하면 안 된다: 월드 아이템이 사라졌다는 알림은 `NetworkService`의 줍기 요청만 보내므로, 다른 클라이언트의 바닥에 없는 음식이 남는다.

**무엇을 굽는지(cook-food-kind, 2026-12-28).** 불 위에 든 날음식의 정의 id를 불이 보이는 접속자 모두에게 보낸다. 가방의 나머지는 보내지 않는다(ADR-009: 거기 서 있으면 보이는 것만). `BuildingService.food_of(player_id)`가 정하고, 굽기 시작할 때와 다음 종류로 넘어갈 때만 `structure_work_started`(`food`)를 낸다. 넘어갈 때는 멈춤 없이 시작이 한 번 더 온다. `_rpc_work_changed`의 다섯째 값, 접속 조각 작업자 행의 셋째 값이다(스키마 4, `BuildInfo.PROTOCOL_VERSION` 38 → **39**). 굽는 본인의 화면도 가방을 보고 짐작하지 않고 이 값을 그린다. 클라이언트는 `""`이거나 올바른 정의 id가 아니면, 그리고 멈춤에 음식이 붙어 있으면 메시지를 버린다. 저장하지 않는다.

**클라이언트.** 미러 항목에 `fuel`(0..`fuel_capacity`, 벗어나면 행을 버린다)이 있다. `CampfireView.fuel`이 불의 크기를 정한다(docs/11 §2.23). 건축 모드가 아니고 겨눈 조각이 없으면 2.5m 안에서 가장 가까운 불이 대상이 되어, 바닥을 겨누지 않아도 장작 넣기와 굽기가 된다. 철거는 겨눠야 한다.

테스트: `campfire_fuel_cooking_test.gd`(규칙·저장), `construction_net_test.gd`(서버와 클라이언트 셋), `structure_interest_net_test.gd`(불 있는 셀로 걸어 들어갈 때), `build_presentation_test.gd`(HUD·대상·불 크기), `structure_net_state_test.gd`(행 검사), `structure_construction_state_test.gd`(미러의 음식).

#### 15.5.2 텃밭 상자와 빗물통(F-7, 2027-01-02)

물을 담는 가구 둘을 위한 규칙이고, 모닥불처럼 정의 데이터로 켠다. 임시 수치는 docs/15 §63, 놀이 규칙은 docs/07 §13. **프로토콜 변경 있음: `BuildInfo.PROTOCOL_VERSION` 50 → 51.**

**정의와 상태**

| 구성 요소 | 계약 |
|---|---|
| `StructureDefinition` | `grows_crops`(심을 수 있다), `water_capacity`(담는 물, 0 = 없음), `water_unit_sec`(텃밭: 물 하나가 가는 시간, 그 밖: 하나가 모이는 시간. 달력 초). `holds_water()`. 가구만 된다 |
| `CropDefinition`, `CropCatalog` | `resources/definitions/crops/*.tres`. `crop_id`, 심는 아이템 `seed_id`, `grow_sec`, `produce_id`·`produce_quantity`, `seeds_min`·`seeds_max`. 씨앗 하나에 작물 하나다 |
| `StructureInstance` | `crop_id`, `crop_sec`(심을 때의 전체 시간), `ripe_at_sec`(흙이 계속 젖어 있을 때 다 자라는 시각), `dry_at_sec`(흙이 마르는 시각, 빗물통은 비어 있었을 시각). 모두 정수 달력 시각이고 쓸 때만 저장한다(docs/14) |
| `FarmRules` | 위 네 필드에 대한 순수 함수: 자란 정도(0~100), 물의 수, 심기, 물 주기, 뜨기, 수확량. 서버와 클라이언트가 같은 `action_of`·`pick`으로 E가 하는 일을 정한다 |

시각으로 저장하므로 셀이 내려가 있는 동안에도, 서버를 껐다 켜도 달력 시계만큼 정확히 자란다. 남은 시간은 `ripe_at - min(지금, dry_at)`이다. 마른 뒤에 물을 주면 말라 있던 만큼 `ripe_at`을 미룬다. 흙에 남은 물은 다음 작물이 쓴다.

**`FarmingService`**(system id `farming`, 상태와 스텝 없음). 요청은 `try_tend(world, player_id, structure_id, item_instance_id)` 하나다. 조각의 상태가 할 일을 정한다: 다 자람 → 거두기, 비어 있음 → 심기, 자라는 중 → 물 주기, 빗물통 → 뜨기. 거부 사유는 `BuildingService.garden_block_reason`(살아 있는지, `unknown_structure`, `structure_not_usable`, `too_far` 2.5m) 다음에 `seeds_missing`, `water_missing`, `soil_wet`, `barrel_empty`, `inventory_full`이다. 구조물의 네 필드는 이 시스템만 `FarmRules`로 바꾸고, 바로 `BuildingService.garden_changed()`를 부른다.

- 심기와 거두기는 시간이 드는 일이라 `CraftingService.start_work(world, player_id, recipe, place_id, finish)`에 맡긴다. 멈추는 조건(0.5m 움직임, 다침, 다른 일), 속도, 모두에게 알리는 행이 제작과 같다. 행의 `recipe_id`는 `plant`·`harvest`, `place_id`는 상자다. 끝나면 `finish`가 실제로 심거나 거두고, 그사이 상자가 바뀌었으면 `garden_changed`로 끝난다(씨앗은 남는다).
- 수확량은 상자 ID와 다 자란 시각으로 씨를 정한 난수에서 나온다. 거두기를 멈췄다 다시 해도 결과가 같다.

**알림.** `BuildingService`가 1초마다 메모리에 있는 상자와 통만 본다(`_gardens`). 자란 정도가 5% 단위를 넘거나 물의 수가 바뀔 때만 `structure_changed`(`cause: "garden"`)를 낸다.

**전선.** 물을 담는 조각의 구조물 행에만 값 셋(`crop`, `growth`, `water`)이 더 붙는다(12개 → 15개). 다른 조각의 행은 그대로다. 클라이언트는 달력 시각을 모르므로 시각이 아니라 상태를 보낸다. 정의와 길이가 맞지 않거나, 범위를 벗어나거나, 아무것도 없는데 자랐다고 하는 행은 버린다. 새 의도 `_rpc_request_tend(request_id, structure_id, item_instance_id)`는 자재 넣기와 요청 한도를 함께 쓰고, 혼자서는 저장을 일으키지 않는다. 보이지 않는 셀의 상자는 없는 구조물로 답한다.

**재료의 종류.** `CraftingRules.KIND_OF`가 기른 것을 종류로 센다(감자와 밀을 뺀 채소 → `vegetable`, 딸기 → `fruit`, 생수 → `boiled_water`). 조리법 파일은 그대로다. `materials_of`는 조리법이 적은 물건을 먼저, 그다음 이 표의 순서로 쓴다. 표는 배가 덜 차는 것부터 적는다. 한 조리법이 종류와 그 종류에 드는 물건을 함께 쓰면 두 번 세므로, 그런 조리법을 넣을 때 고쳐야 한다.

**작물 여덟(f7-farming-2, 2027-01-02).** 시금치, 당근, 콩, 양배추, 고추, 밀, 옥수수, 호박은 데이터와 모델만 더한 것이고 규칙과 메시지는 그대로다. **프로토콜 51 → 52**는 새 아이템, 요리법, 작물을 모르는 이전 클라이언트를 막는다.

**소리.** 새 메시지 없이 클라이언트가 이미 아는 것에서 낸다. 심고 거두는 소리는 `CookPose`가 손이 내려갈 때마다(행의 `recipe_id`가 `harvest`면 뜯는 소리), 물 소리는 `StructureVisuals`가 상자의 물이 늘거나 통의 물이 줄 때 낸다. 둘 다 사람이 한 일로만 그렇게 바뀐다. 처음 보이는 조각과 다시 접속한 뒤의 첫 행은 소리가 없다.

테스트: `farming_rules_test.gd`(승인된 작물, 시간 규칙, 수확량, 재료를 쓰는 순서), `farming_service_test.gd`(서버 규칙·저장), `farming_net_test.gd`(서버와 클라이언트 셋, 위조 요청), `garden_view_test.gd`(안내·모델·행 검사), `garden_session_test.gd`(실제 접속 화면에서 E).

### 15.6 구조물 주위 좀비 내비게이션과 선 차단(P3-6, docs/00 ADR-027, system id `navigation`)

**구성 요소와 의존 방향**

| 구성 요소 | 계약 |
|---|---|
| `NavigationSettings` (`data/tuning/navigation_settings.tres`) | 결정적 예산은 `max_expanded_nodes`(검색당 누적 2048), `max_planning_nodes_per_tick`(틱 전체 48), `max_search_nodes_per_tick`(검색 하나당 틱 slice 8), `max_plans_per_tick`(8)이다. `max_search_radius_m`(60m), `replan_goal_distance_m`(1m), `replan_timeout_sec`(1초), `min_plan_interval_sec`(0.25초)를 둔다. `max_search_msec`와 `max_planning_msec_per_tick`은 기본 0(OFF)인 운영자용 비결정적 안전장치다. 전부 `validate()`에서 유한값·양수/0 이상을 검사한다 |
| `GridPathSearch` / `GridPathFinder` | `GridPathSearch`는 검색마다 열린 heap, g-score, came-from, 닫힌 집합, 조회한 변 메모를 소유하는 8방향 weighted A* 상태 객체다. `advance(node_budget)`가 일부 노드만 확장하고 미완료 상태를 보존한다. `GridPathFinder.begin_search`는 상태를 만들고 `find_path`는 같은 상태 기계를 한 slice로 끝까지 실행하는 호환 API다. 둘은 같은 `GridPathResult(found, bound_hit, expanded_nodes, waypoints)`를 낸다 |
| `NavigationService` | `ServerSystem` id `navigation`. `ServerComposition`이 `building` 뒤에 등록한다. `BuildingService.grid`, `is_edge_blocked`, `blocking_edge_count`, `resolve_movement_step`의 공개 면만 읽는다. `begin_search`로 독립 검색 객체를 만들며 저장 문서·틱 작업·전역 그래프는 없다 |
| `ZombieService` | 목표까지의 직선이 막혔을 때 계획 요청을 FIFO에 넣고 검색 객체를 좀비별 임시 상태로 보관한다. 틱마다 각 대기 검색을 최대 한 번 진행한 뒤 미완료 검색을 FIFO 꼬리에 넣는다. 경로·검색·큐·재탐색 시각은 저장하지 않는다. `last_plan_count`, `total_plan_count`, `last_plan_node_count`, `last_plan_msec`와 테스트용 좀비별 진단값을 둔다 |

**경로 규칙**

- 건축 모듈 크기의 XZ 타일을 노드로 삼고 상하좌우 비용 1, 대각선 비용 √2인 8방향 제한 탐색을 쓴다. 대각선은 연속 이동의 모서리 오차를 피하려고 출발 쪽과 도착 쪽 직교 변이 모두 열렸을 때만 허용한다.
- 시작 타일은 좀비 위치, 목표 타일은 현재 이동 목표다. 결과 waypoint는 시작점을 빼고 중간 타일 중심을 지나 마지막에는 정확한 목표 위치를 쓴다.
- 검색은 시작점 기준 `max_search_radius_m` 밖으로 나가지 않고 여러 틱의 누적으로 검색당 `max_expanded_nodes`를 넘지 않는다. 틱 예산에 닿았지만 heap이나 검색당 상한이 남았으면 `bound_hit`가 아니라 pending이며 다음 틱에 같은 heap·점수·부모·변 메모에서 계속한다. heap 소진은 확정 경로 없음, 누적 노드/반경/선택적 시간 상한 도달은 `bound_hit`다. `max_search_msec > 0`인 경우만 wall-clock으로 조기 중단하며 기본값 0에서는 노드 수만 결정을 바꾼다. 확정 실패 뒤 좀비는 P3-4a의 직선 걸음을 그대로 시도한다.
- 직선 경로가 열려 있으면 이전과 비트 단위로 같은 방향·속도 계산을 사용하고 경로 탐색을 하지 않는다. 플레이어 이동은 `ServerWorld.step_movement`와 P3-4a 충돌만 사용하며 이 A*를 사용하지 않는다.
- pending 중 목표가 최초 검색 목표에서 `replan_goal_distance_m`보다 움직이거나 `BuildingService.blocking_edge_count()`가 바뀌면 부분 검색을 버리고 현재 위치·목표에서 새로 시작한다. 개수가 같은 교체는 이 공개 면만으로 알 수 없으므로, 완성 경로는 따라가기 전에 현재 위치→다음 waypoint 선분을 다시 검사한다. `replan_timeout_sec`에는 목표 직선이 열렸는지 재검사하고 여전히 막힌 유효 우회는 유지한다. 확정 실패 뒤도 `min_plan_interval_sec`보다 자주 새 검색을 요청하지 않는다.
- 추격 대상이 보이지 않아도 30m 안이면 현재 서버 위치가 목표이므로 위의 `replan_goal_distance_m`·`replan_timeout_sec`·틱별 예산이 그대로 적용된다. 별도 경로 계산이나 예산 증가는 없고, 추격 상태·대상 ID·마지막 추적 위치는 기존 좀비 저장에 들어가지만 경로와 pending 검색은 저장하지 않는다.
- 중복 없는 FIFO를 라운드로빈으로 쓴다. 틱 시작 때 있던 요청 중 최대 `max_plans_per_tick`개를 각 한 번만 처리하고, 검색 하나에는 최대 `max_search_nodes_per_tick`만 주며, 미완료 검색은 꼬리로 보낸다. 모든 검색의 합은 `max_planning_nodes_per_tick`을 넘지 않는다. 따라서 긴 검색 하나가 한 틱이나 연속 틱의 선두를 독점하지 않는다. `max_planning_msec_per_tick > 0`인 경우에만 검색 사이 wall-clock 안전장치도 적용한다. ACTIVE 셀 좀비만 이동·탐색한다.
- 영속 경로/변 캐시는 없다. 같은 검색에서는 틱이 바뀌어도 같은 변을 한 번만 `BuildingService.is_edge_blocked(slot)`으로 읽고, 검색 완료·무효화 때 상태와 함께 폐기한다. 전체 맵이나 셀 그래프를 다시 만들지 않는다.

**시야·공격 선 차단 seam**

- `ServerSystem.is_line_blocked(from, to) -> bool`의 기본값은 false다. `ServerWorld.is_line_blocked`가 등록 순서대로 시스템을 물어 하나라도 막으면 true를 돌려준다.
- `NavigationService`는 건축 서비스의 현재 막는 변으로 선분을 추적한다. 완공/손상된 벽과 닫힌 문만 막고, 열린 문·바닥·blueprint/constructing/destroyed는 막지 않는다. 창문 벽과 울타리도 막지 않는다(f12-window-fence-bed, §15.4.1).
- `ZombieService._visible_target`은 기존 거리·시야각·가시성 배율을 통과한 뒤 이 선을 확인한다. `_attack`도 피해 적용 직전에 다시 확인하므로 같은 판단 사이에 문이 닫혀도 벽 너머 피해를 주지 않는다.
- 청각(`NoiseService.query_audible`)은 선 차단을 묻지 않는다. 이 티켓에서 소음은 벽을 통과한다. 줍기·아이템 사용·거래 같은 다른 거리 판정도 범위 밖이다. 플레이어와 NPC의 근접 공격은 f12-window-fence-bed부터 이 선에 막힌다(§15.4.1).

**테스트**: `grid_path_finder_test.gd`(기존 경로 규칙·상한, 한 번에 끝낸 검색과 3노드씩 재개한 검색의 경로/확장 수 동일), `zombie_navigation_test.gd`(목표 이동·문 변경 때 부분 검색 폐기, 1노드 slice 12개 라운드로빈 완료, 느린 변 조회에서도 재개 결과 결정성, 기본값 40m 벽 20초 수용, 먼 쪽 문만 열린 건물/닫힌 건물, 청사진·보관 상자는 막지 않음), `map_navigation_test.gd`(테스트 맵을 시드한 월드의 house_a: 바깥 변 전부 막힘, 닫힌 문이면 못 들어가고 문 너머로 보지도 치지도 못함, 연 문으로는 먼 쪽 벽 뒤에서 돌아 들어감), 기존 좀비·건축·셀 테스트, `navigation_measure_test.gd`(검색과 기본 48노드 틱 측정)를 포함한다. scheduling 의존 4ms wall-clock 측정은 `ZSS_RUN_WALL_CLOCK_NAV_MEASURE=1`일 때만 실행한다.

### 15.7 P3-4b 구조물 표시와 건축 입력

클라이언트 표시 계층만 추가했다. 서버·도메인·프로토콜은 바꾸지 않았다. PERF-2 전에는 `StructureVisuals`가 미러의 구조물마다 노드 하나를 유지했으나, 이제 payload마다 한 번 오는 `changed`를 듣고 정의·완성 상태별 MultiMesh를 다시 만든다(§16.2). 문만 개별 노드다. 바닥은 납작한 상자, 벽은 변 위의 얇은 상자, 문은 더 얇은 상자이며 열린 문은 90도 돌아간다. `blueprint`와 `constructing`은 반투명 재질과 가까운 범위의 자재·진행률·작업자 수 `Label3D`, `completed`는 불투명 재질이다. 위치는 `StructureGrid.tile_center`/`slot_anchor`와 미러의 슬롯을 쓴다.

`BuildModePolicy`는 노드가 없는 순수 계산이다. 카메라 광선과 바닥 평면의 교점, 타일, 가장 가까운 변, 회전, 맵 경계·미러 슬롯·본인 미러 위치로 추정한 프리뷰 유효성, 카메라가 조준하면서 본인 행동 사거리 안에 있는 구조물 대상을 계산한다. 이 계산은 프리뷰일 뿐이며 배치·자재·작업·취소·철거·문 판정은 모두 서버가 한다. 서버가 모듈 크기를 전송하지 않으므로 `BuildingSettings.load_or_default()`의 `grid_module_m`를 읽는다(PROVISIONAL P3-181).

`BuildPresentation`은 표시와 입력 연결부다. `StructureNetModule.client_state`, `work_of`, `workers_of`를 읽고 `request_place`, `request_deliver`, `request_work`, `request_cancel`, `request_demolish`, `request_door`만 호출한다. 모든 답은 기존 `structure_result`에서 받아 `StructurePresentationFormatter`의 한국어 문구로 HUD에 표시한다. 로컬 작업 중지는 `work_changed`의 사유도 표시한다. `ClientView`에는 이 객체의 생성과 프레임 호출만 붙였다.

입력은 `ClientPresentationSettings` Resource와 `ClientInputActions`에 있다: L 건축 모드, 1/2/3 바닥·벽·문(P3-3b §15.8에서 4 보관 상자, campfire에서 5 모닥불, f12-workbench에서 6 작업대, f12-window-fence-bed에서 7 창문 벽·8 울타리·9 울타리 문·0 침대 추가. 숫자 키를 모두 써서 다음 조각인 바리케이드부터는 건축 모드에서 Tab으로 여는 건축 메뉴로만 고른다, §15.4.3). 바닥과 그 위의 가구 가운데 조준되는 것은 가구이고, 바닥만 아직 짓는 중이면 바닥이다(`BuildModePolicy`). 가구는 고른 방향대로 돌려 그리고, 바닥이 있으면 그 높이만큼 올린다, `.` 회전, 건축 모드의 왼쪽 클릭 배치(공격 억제), M 자재 넣기, `,` 작업 시작/중지, Delete 청사진 취소/완공 조각 철거다. E는 행동 사거리 안에서 카메라가 조준한 완공 문이 있으면 문을 우선 열고 닫으며, 그런 문이 없으면 기존의 가장 가까운 바닥 아이템 줍기다(P3-189). 문이 E를 가져가는 동안에는 건축 HUD에 "문 열기/닫기 [E] (줍기보다 먼저)" 줄이 붙는다(P3-201). 보관함(P3-3, §15.3)은 E를 쓰지 않고 H/J/K/U/I만 쓴다. 그래서 `ClientPresentationSettings`가 배정하는 키는 P3-3의 22개에 건축 9개를 더해 31개이고, 서로 다른지(`validate`)와 이동·줍기 키와 겹치는지(`keys_shared_with`)를 모두 함께 검사한다.

P3-3과 합친 뒤의 규칙: 건축 HUD(`%BuildLabel`)는 보관함 HUD(`%ContainerLabel`, 오른쪽 위 y 190~420) 아래 y 428~580에 둔다(P3-202). 구조물 배치 인스턴스는 미러에 있는 동안만 산다. 관심 셀을 벗어난 구조물은 서버가 보내는 `removed` 묶음 뒤의 `changed`에서 배치가 다시 만들어지고, 접속 조각(`apply_join`)이 미러를 통째로 바꿀 때도 같은 한 번의 `changed`로 stale instance가 사라진다(P3-203, PERF-2에서 구현 방식 갱신). 테스트 맵 건물(`MapContentService`, 전용 서버에서만 놓는다)은 서버 규칙으로 놓고 완공한 보통 구조물이라 클라이언트는 따로 다루지 않는다(배치자가 없어 취소·철거는 서버가 `not_owner`로 거부한다, P3-204).

헤드리스 테스트는 순수 계산·문구·시그널 기반 노드 생명주기와 실제 `NetTestCluster` 클라이언트에서 L→1→왼쪽 클릭→M→`,` 흐름을 검증했다. 실제 창의 재질·크기·라벨 가독성·HUD 배치는 확인하지 않았다.

### 15.8 지을 수 있는 보관 상자(P3-3b)

`StructureDefinition.container_definition_id`가 완공 뒤 만들 보관함 정의를 데이터로 가리킨다. 개발용 `dev_storage_box`는 이동을 막지 않는 조각(f12-workbench부터 `FURNITURE`)이며 목재 4·못 2, 작업 6초, 전용 시각 크기를 정의에 둔다. `dev_storage_box_container`는 16칸이고 `loot_table_id = ""`라서 빈 상태로 바로 열린다. ID를 코드에 분기해 넣지 않는다.

링크의 수명 주인은 구조물이다. 청사진의 `StructureInstance.container_id`는 비어 있다. 완공 직전에 `ContainerService.create_container(world, definition_id, tile_center, "", source_key, structure_id)`를 호출하고 성공한 ID를 구조물에 기록하며, `ContainerInstance.structure_id`에는 역참조를 기록한다. 컨테이너 생성에 실패하면 구조물은 진행률 100%의 미완공 상태로 남아 기존 완공 재시도 주기에 다시 시도한다. `source_key = "structure/<structure_id>"`도 중복 생성을 막는다. 두 필드는 셀 문서와 world_state에 함께 저장되어 셀 해제·복구와 서버 재시작 뒤에도 같은 ID와 내용물을 유지한다. 기존 테스트 맵 보관함은 `structure_id = ""`이고 변경되지 않는다.

완공 상자 철거는 먼저 링크와 내용물을 검사한다. 내용물이 하나라도 있으면 `container_not_empty`로 아무 변화 없이 거부한다. 비어 있으면 보관함 세션을 닫고 보관함·전용 인벤토리를 제거한 뒤 구조물을 제거하며, 구조물의 기존 `demolish_refund_percent`(개발용 50%, 종류별 내림)를 그대로 적용한다. 취소는 청사진만 없애고 보관함을 만들지 않는다.

P3-3b가 더한 RPC나 행 필드는 없다. 구조물과 보관함은 각각 기존 `StructureNet`·`ContainerNet` 관심 셀 복제를 쓰고, 내용물은 연 플레이어에게만 간다. 철거 때 기존 `_rpc_containers_removed`를 이용하므로 `BuildInfo.PROTOCOL_VERSION`은 15 그대로다. 클라이언트는 키 4로 상자를 선택하고 `StructureVisuals`가 정의의 `visual_size_m`으로 그린다. 청사진은 다른 조각처럼 반투명이고 완공 뒤 기존 보관함 마커와 H/J/K/U/I HUD가 붙는다.

**잠금(F-4, f4-box-lock, 2027-01-03, 임시 수치와 미확인 항목은 docs/15 §64).** 주인은 상자를 지은 사람이다. 보관함은 주인을 따로 적지 않고 `owner_of`가 연결된 구조물의 `StructureInstance.placed_by`를 읽는다. 그래서 이 티켓 전에 지은 상자도 잠글 수 있고, 구조물이 없는 것(맵의 보관함, 시체)은 주인이 `""`라 누구도 잠그지 못한다(`container_not_owner`).

- 상태는 `ContainerInstance.locked` 하나다. 저장 키 `locked`는 없으면 `false`로 읽고(스키마 번호는 그대로), 있으면 bool이어야 한다. 승인되면 결과를 보내기 전에 월드를 저장한다.
- 잠긴 상자는 주인만 연다. 주인은 풀지 않고 연다. 잠그는 순간 남이 열어 두었으면 그 세션이 `container_locked`로 닫히고, 주인의 세션은 그대로다. 꺼내기와 넣기는 열려 있어야 하므로 따로 검사하지 않는다.
- NPC는 잠긴 보관함에서 아무것도 꺼내지 않는다(`NpcBehaviours`).
- 주인은 플레이어 ID다. 죽고 새 캐릭터로 시작해도 같은 플레이어면 주인이다. 철거 규칙(지은 사람만, 빈 상자만)은 그대로다.
- 보관함 행에 주인과 잠금이 더해져 **프로토콜 52 → 53**, 접속 조각 스키마 2 → 3. 지은 사람의 플레이어 ID가 클라이언트에 가는 것은 처음이다(구조물 행에는 없다). 관심 셀 안의 사람에게 가고 화면에는 이름이 나오지 않는다(docs/15 §64 BX-08).
- 클라이언트는 미러의 `owner_id`와 `locked`로 안내와 이름표를 만들고, `ContainerMarkers`가 자물쇠 모델을 상자 앞면에 건다(`StructureVisuals.completed_storage()`가 상자가 선 자리와 방향을 준다). 이미 알던 보관함의 잠금이 바뀔 때만 소리를 낸다.

검증은 `tests/unit/storage_box_test.gd`(청사진·완공·취소·철거·정확한 수량·셀 왕복·저장 재시작, 잠금 규칙과 옛 저장)와 `tests/integration/construction_net_test.gd`의 P3-3b 사례(A가 짓고 B가 넣고 A가 꺼냄, 원거리 비공개, 내용물 철거 거부와 빈 상자 철거), `build_presentation_test.gd`·`trade_presentation_test.gd`의 키 충돌 검사에 있다. 임시 수치와 미확인 항목은 docs/15 §15.8이다.

## 16. 성능 기반 (2026-11-17)

### 16.1 저장을 메인 스레드 밖으로 (PERF-1)

`WorldPersistence`는 저장을 두 단계로 나눈다. 메인 스레드는 라이브 월드에서 `world_state`, 플레이어, 로딩된 셀 문서를 만들고 JSON 안전성을 검증한 뒤 깊은 복사한 스냅숏을 만든다. 워커는 저장 루트와 그 스냅숏만 받아 JSON 직렬화부터 docs/10의 임시 파일 검증·백업·rename·manifest-last 절차까지 수행한다. 워커는 Node, SceneTree, `ServerWorld`, 시스템 객체를 읽지 않는다. 결과 콜백, 로그, 셀 상태 전이는 메인 스레드에서만 한다.

동시에 디스크에 쓰는 작업은 하나다. 진행 중 요청 뒤의 요청은 가장 최신 스냅숏 하나로 합쳐져 후속 저장 한 번이 된다. 각 요청 ID는 자신을 포함한 쓰기가 끝난 뒤 `save_completed(request_id, error)`로 완료된다. 워커 작업은 비동기 완료와 `save_now_and_wait` 양쪽 모두 `WorkerThreadPool.wait_for_task_completion`으로 회수한다. 종료는 마지막 상태를 새로 캡처해 진행 중 저장 뒤의 후속 저장으로 합친 다음 끝날 때까지 기다린다. 직접 만든 테스트·도구 `WorldPersistence`는 기존 즉시 디스크 계약을 보존하려고 생성자 기본을 동기로 두고, 전용 서버는 기본값이 켜진 `AppSettings.background_world_saves`를 명시적으로 넘긴다.

셀 해제는 `PRELOADED → SAVING` 뒤 비동기 완료를 기다린다. 성공한 세대가 그 셀의 최신 상태를 포함한 뒤에만 `UNLOADING → UNLOADED`로 가며, 실패하면 `PRELOADED`로 돌아간다. 저장 중 다시 필요해진 셀도 성공 뒤 메모리에 남는다. 따라서 §15.1의 “저장 성공 전에는 해제하지 않는다” 규칙은 쓰기 스레드가 바뀌어도 그대로다.

전용 서버의 `NetworkService`는 다음 사용자 정의 성능 모니터를 등록하고 종료 때 제거한다: `server/tick_time_ms`, `server/zombie_step_time_ms`, `server/planning_nodes_per_tick`, `server/loaded_cells`, `server/active_cells`, `server/save_build_time_ms`, `server/save_write_time_ms`, `server/saves_coalesced`. 모두 진단값이며 게임 규칙·예산·분기에 쓰지 않는다.

### 16.2 클라이언트 묶음 그리기와 ENet 압축 (PERF-2)

`WorldItemMarkers`는 바닥 아이템 몸체 전체를 `MultiMeshInstance3D` 하나로 그린다. `ContainerMarkers`는 수색 전/후 재질별 두 배치로 나누고, `ClientView`의 좀비는 상태 색별 배치로 나눈다. `StructureVisuals`는 정의와 완성/청사진 재질별로 바닥·벽·보관 상자를 묶으며, 열고 닫을 때 회전하는 문만 개별 노드로 남긴다. 미러가 바뀌면 ID 정렬 순서로 `instance_count`와 변환을 다시 쓰므로 제거된 인스턴스가 뒤에 남지 않는다. 구조물 join의 행별 신호는 듣지 않고 payload당 한 번 오는 `changed`만 들어 370행도 한 번만 재구축한다.

몸체와 라벨의 수명은 분리했다. 몸체는 관심 미러에 있는 한 전부 배치에 남고, `ClientPresentationSettings`의 `world_item_label_distance_m`(12m), `container_label_distance_m`(16m), `structure_label_distance_m`(20m) 안의 항목에만 `Label3D`를 만든다. 플레이어가 0.25m 이상 움직였을 때 라벨 집합만 갱신하며 몸체 MultiMesh는 건드리지 않는다. 기존 표시 내용·위치·색, 좀비 상태별 자세, 청사진 진행 문구와 문 회전은 유지한다.

`NetworkSettings.compression_mode`는 `NONE/RANGE_CODER/FASTLZ/ZLIB/ZSTD`만 허용하고 기본값은 FASTLZ다. `NetworkService`는 서버와 클라이언트 모두 ENet peer 생성 직후 호스트에 같은 모드를 설정한다. 모드가 다르면 handshake 이전에 연결이 실패하므로 클라이언트의 연결 시작 로그가 자기 모드와 공통 설정 조건을 명시하고, 뒤이어 일반 연결 실패 로그가 남는다. 전선 payload는 바뀌지 않아 프로토콜 버전은 15 그대로다.

회귀 테스트는 아이템·보관함·구조물의 배치 개수와 add/move/remove 변환, 거리 제한 라벨, 관심 셀 이동 때 좀비/아이템의 추가·제거, 동일 압축 접속과 다른 압축 미접속을 검사한다. 측정 방법과 값은 docs/15 §16.2에 기록했다.

## 17. Phase 4 구현 현황

Phase 4(docs/13 §6, §16) 티켓의 계약을 티켓마다 한 절씩 적는다. 임시 수치와 확인하지 못한 것은 docs/15 §17, 결정이 필요한 것의 기본값은 docs/13 §16.3(D1~D13)이다.

### 17.1 NPC 정체성·정적 정의·고유 ID·셀 저장(P4-1, system id `npc`)

서버 쪽 기반이다. NPC는 아직 **생각하지도 움직이지도 않는다**(스케줄러 P4-3, 행동 선택 P4-4, 실행 P4-5a). 클라이언트 복제는 P4-7이라 지금은 클라이언트에 아무것도 가지 않는다. `PROTOCOL_VERSION`은 바꾸지 않았다(새 RPC·새 메시지가 없다). 이 절이 docs/10 §3의 `npcs/<npc_id>.json` 배치보다 우선한다: NPC는 좀비·보관함처럼 **서 있는 셀의 문서**에 저장한다.

**정의와 설정(`scripts/domain/npc/`, 노드 없음)**

| 구성 요소 | 계약 |
|---|---|
| `NpcDefinition` (`resources/definitions/npcs/*.tres`) | `definition_id`(snake_case, 저장됨), `display_name`(1~32자), `appearance`(`{slot_id: option_id}`, 플레이어 캐릭터와 같은 `AppearanceCatalog` 선택), `age_group`(`young_adult`·`adult`·`middle_aged`·`elder`), `background_tags`(snake_case, 16개 이하), 성격 11축(docs/05 §3의 이름 그대로, 각각 0~1, `personality()`), 능력 8개(`skill_combat`·`skill_medical`·`skill_farming`·`skill_cooking`·`skill_construction`·`skill_maintenance`·`skill_crafting`·`skill_social`, 0~1, `skills()`), `job_role`(docs/05 §12의 11개 중 하나 또는 `""`), 집·작업 지점 참조 `home_building_id`+`home_tile_offset`, `work_building_id`+`work_tile_offset`(맵 콘텐츠의 건물 ID와 그 건물 원점에서 센 타일). `validate()`, `validate_against(appearance_catalog)`(모든 외형 칸의 실제 선택지여야 한다). 성격은 행동을 강제하지 않는 가중치이고 이름은 진단이 아니다 |
| `NpcCatalog` | `load_directory()`(하위 폴더는 읽지 않는다), `add`, `has`, `get_definition`, `definition_ids()`, `validate_against(appearance_catalog)` |
| `NpcRoster` (`resources/definitions/npcs/rosters/dev_npc_roster.tres`) | 한 월드에 처음부터 사는 NPC 명단: `roster_id`(저장됨), `content_version`, `map_id`(지점이 가리키는 맵 콘텐츠), `npc_definition_ids`(배치 순서). `validate()`, `validate_against(definitions, map_content, grid, max_npcs)`(정의 존재, 집 지점이 그 맵 건물 안의 타일이고 보관함 타일이 아님, 두 NPC가 같은 집 지점을 쓰지 않음, 작업 지점이 있으면 같은 검사, 인원 ≤ 상한). 순수 함수 `building_of`, `spot_error`, `spot_position(map_content, grid, building_id, tile_offset)`(그 타일의 중심, 없으면 null), `load_or_null()` |
| `NpcSettings` (`data/tuning/npc_settings.tres`) | `max_npcs`(50: 월드 전체 NPC 수의 상한, 메모리에 없는 셀의 NPC도 센다), `world_seed`(20261119, 0~2^53-1). `validate()` |
| `CompositionConfig` | 필드 셋이 늘었다: `npc`, `npc_definitions`, `npc_roster`(기본 **null**). `validate()`가 앞의 둘과, 명단이 있으면 그것을 정의·맵 콘텐츠·격자·상한에 대해 검사한다(명단이 있는데 `map_content`가 없으면 오류) |

개발용 명단은 다섯 명이다: 한서윤(`dev_npc_seoyun`, 간호사, medical, 집 house_a·작업 clinic), 오태식(`dev_npc_taesik`, 목수, construction, house_b·warehouse), 민지호(`dev_npc_jiho`, 학생·배달, gathering, house_c·store), 강말순(`dev_npc_malsun`, 농부, cooking, house_a·shed), 류도현(`dev_npc_dohyun`, 정비사, maintenance, house_b·garage). 값은 전부 손으로 적은 임시 값이다(docs/15 P4-004).

**런타임 모델(`NpcState`)**: `npc_id`(`npc_<번호>`, 월드의 `EntityIdGenerator`·`EntityRegistry`, 종류 `npc`), `definition_id`, `position`, `yaw`(플레이어·좀비와 같은 규약), `simulation_tier`(`frozen`/`near`/`far`, 실행 중에 정하고 **저장하지 않는다**), `created_at`(달력 월드 시간), `last_simulated_world_time`(아래 "월드 셀"), `rng`(NPC별 `RandomNumberGenerator`, seed·state를 문자열로 저장), 구성 요소 슬롯. `to_dict()`/`from_dict()`(모양만 검사: 스키마 1, ID 형식, 유한한 수, seed·state는 정수 문자열, 슬롯마다 `schema_version` ≥ 1). `seed_for(world_seed, npc_id)` = 문자열 `"npc|<시드>|<ID>"`의 SHA-256 앞 15자리 16진수(엔진 전역 난수·문자열 해시에 의존하지 않는다). NPC는 만들 때 `NpcSettings.world_seed`와 자기 ID로 seed를 받고, 그 뒤로는 저장된 state를 이어 쓴다. 이 시스템 어디에서도 엔진 전역 난수를 쓰지 않는다.

**`NpcService`(`scripts/domain/npc/npc_service.gd`, `ServerSystem`)**: `ServerComposition`이 맵 콘텐츠 뒤, 거래 앞에 등록한다.

- 서버 규칙: `spawn_npc(world, definition_id, position, yaw = 0.0) -> ActionResult`(행위자·사거리 없음. 메모리에 있는 셀의 어느 위치에나. 실패: `unknown_npc_definition`, `bad_position`(유한하지 않거나 플레이 영역 밖, yaw 포함), `cell_not_loaded`, `npc_limit`(경고 로그), `npc_id_failed`. 거부된 생성은 ID를 쓰지 않는다. 성공 이벤트 `npc_spawned`), `remove_npc(world, npc_id)`(메모리에 있는 NPC만. ID는 **은퇴**(tombstone)해 다시 쓰이지 않고 오래된 셀 파일에서도 돌아오지 않는다. 실패 `unknown_npc`), `set_npc_transform(world, npc_id, position, yaw) -> bool`(NPC의 위치를 바꾸는 **유일한** 창구. 셀 색인을 맞추고, 메모리에 없는 셀·플레이 영역 밖·유한하지 않은 값은 거부하고 `blocked_move_count`에 센다. 시뮬레이션되지 않는 셀로 들어가면 그 자리에서 멈추고, 시뮬레이션되는 셀로 들어오면 깨어난다. 벽은 검사하지 않는다: 움직이는 쪽이 먼저 `ServerWorld.resolve_movement`를 부른다), `set_simulation_tier(npc_id, tier) -> bool`(깨어 있는 NPC를 `near`/`far`로. P4-3 스케줄러의 몫), `mark_npc_dirty(npc_id)`(그 NPC와 함께 저장되는 것이 바뀌었다).
- 조회: `has_npc`, `get_npc`(읽기 전용), `npc_ids()`(메모리, 정렬), `npc_count()`, `npc_ids_in_cell(cell_id)`, `is_awake`, `awake_npc_ids()`(정렬: 처리 순서가 결정적이다), `awake_count()`, `definition_of(npc_id)`, `npc_document(npc_id)`(지금 저장되면 쓰일 문서), `population_count()`·`population_ids()`(월드 전체, 메모리에 없는 NPC 포함), `is_seeded(roster_id = "")`, `seeded_npc_ids(roster_id)`, `seeded_npc_id(roster_id, definition_id)`.
- 시그널(P4-7이 듣는다. 이벤트 큐는 없다): `npc_entered(npc_id)`(생성 또는 셀 로딩으로 메모리에 들어옴), `npc_left(npc_id, retired)`(셀 해제 또는 제거), `npc_woke(npc_id)`, `npc_slept(npc_id)`.
- 진단: `last_step_msec`(단계가 없으면 0), `blocked_move_count`, `last_seed_report`(배치한 NPC 수, 로딩한 셀, 해제 횟수, 걸린 시간 µs).
- `step()`은 등록된 단계만 차례로 부른다. 단계가 없는 지금은 아무것도 하지 않는다(빈 틱 비용 0).

**구성 요소 계약(`NpcComponent`)**: NPC 한 명과 함께 저장되는 상태 한 조각이다(욕구, 일정, 인벤토리, 감정·기억…). 뒤 티켓은 이 클래스를 상속한 **파일을 더하고** `ServerComposition`의 NPC 등록 자리에 `npcs.register_component(component_id, factory)` 한 줄을 넣는다. `NpcState`·`NpcService`는 고치지 않는다.

| 함수 | 계약 |
|---|---|
| `component_id() -> String` | snake_case, 64자 이하. NPC 저장 문서의 슬롯 키이기도 하다. 한 번 저장된 뒤에는 바꾸지 않는다 |
| `schema_version() -> int` | `to_document()` 모양의 버전(≥ 1). `NpcService`가 문서에 `schema_version` 키로 넣는다(구성 요소는 그 키를 쓰지 않는다). 옛 버전의 변환은 구성 요소의 `restore_document`가 한다 |
| `on_created(npc, definition, clock)` | 저장된 문서가 없는 NPC의 처음 값: 새로 생긴 NPC, 그리고 **이 구성 요소가 생기기 전에 저장된 NPC**. `clock`으로 두 시간 축을 읽는다 |
| `to_document() -> Dictionary` | JSON-safe. Node·Resource·RID 금지, 64비트 값은 문자열 |
| `restore_document(document) -> 오류` | 먼저 검증하고 **자기 자신만** 바꾼다. NPC가 메모리에 들어오기 전에 불리며, 오류가 하나라도 있으면 그 문서(셀 또는 월드)의 NPC 전부가 로딩되지 않는다 |
| `on_attached(world, npc)` / `on_detached(world, npc, retired)` | NPC가 메모리에 들어온 뒤 / 나가기 직전. 구성 요소 밖의 것(보관함식 전용 인벤토리, 지점 예약)은 여기서 잡고 여기서 놓는다. `retired`가 true면 영영 없어진 것이다 |

- 등록은 첫 NPC가 생기거나 복구되기 전에만 된다(뒤에는 `ERR_UNAVAILABLE`). `factory`는 인자 없이 새 인스턴스를 돌려주는 Callable이고, 등록할 때 한 번 불러 ID가 맞는지 확인한다(`ERR_INVALID_DATA`). 중복은 `ERR_ALREADY_EXISTS`, 잘못된 ID는 `ERR_INVALID_PARAMETER`.
- 생성·복구 순서는 구성 요소 ID의 사전순이다(결정적).
- **등록되지 않은 구성 요소의 저장 문서는 그대로 보관했다가 그대로 다시 저장한다**(경고 로그 한 번). 어떤 기능이 빠진 빌드로 저장을 열었다 닫아도 그 기능의 데이터가 사라지지 않는다.
- 저장되는 값이 바뀌면 `NpcService.mark_npc_dirty(npc_id)`를 부른다. 셀 문서는 저장 사이에 캐시되므로(PERF-3) 빠뜨리면 강제 종료 때 그 변화가 사라질 수 있다.
- 난수는 `npc.rng`만 쓴다.

**단계 계약(`NpcStage`)**: 틱마다 NPC를 위해 하는 일 한 종류다(스케줄러 P4-3, 실행기 P4-5a…). 뒤 티켓은 이 클래스를 상속한 파일을 더하고 `npcs.add_stage(stage)` 한 줄을 넣는다. 더한 순서대로 불린다.

| 함수 | 계약 |
|---|---|
| `stage_id() -> String` | snake_case. 저장 키이기도 하다 |
| `on_npc_entered(world, npc)` / `on_npc_left(world, npc, retired)` | NPC가 메모리에 들어옴(생성·셀 로딩) / 나감(셀 해제·제거). 메모리에 없는 NPC에는 닿을 수 없다: 살아남아야 하는 것은 구성 요소에 둔다 |
| `on_npc_woke(world, npc)` / `on_npc_slept(world, npc)` | 그 NPC의 셀이 시뮬레이션되기 시작함 / 멈춤. 순서는 항상 entered → woke → … → slept → left |
| `step(world, npcs, action_delta, world_delta)` | 틱마다 한 번(`WorldCellService`가 그 틱의 셀 상태를 바꾼 뒤). 시계가 멈추면 두 delta 모두 0. 단계는 `npcs.awake_npc_ids()`를 보고 자기 주기를 따로 가진다(매 틱 전원의 전체 AI 금지, AGENTS.md §6) |
| `to_world_document()` / `restore_world_document(document)` | 단계 자체가 재시작 뒤에도 가져야 하는 것(NPC별 값은 구성 요소). world_state `systems.npc.stages.<stage_id>`. 등록되지 않은 단계의 문서도 그대로 보관했다가 다시 저장한다 |

**월드 셀**(§15.1의 훅 다섯 그대로): NPC는 `ServerWorld.cell_index`에 종류 `npc`로 위치의 셀 아래에 들어간다.

- 시뮬레이션 정지(D4): ACTIVE 셀의 NPC만 "깨어 있다"(`is_awake`, 단계 `near`). 다른 셀의 NPC는 상태·RNG까지 그대로 멈춘다(`frozen`). 요약 따라잡기는 없다(docs/16 K, 별도 티켓).
- `last_simulated_world_time`: 그 NPC가 언제까지 시뮬레이션됐는가. 멈출 때 그 시각을 적는다. 깨어 있는 NPC의 저장 문서에는 **문서를 만든 시각**이 들어간다(복구된 NPC는 그 시각까지 시뮬레이션된 채 멈춰 있는 것이므로). 그래서 같은 달력 시각에 만든 문서는 저장·재시작 여부와 무관하게 같다.
- 복구는 먼저 전부 검증한다: 스키마 버전, 각 NPC의 모양, 정의 존재, 플레이 영역 안의 위치, 문서 안의 ID 중복, 구성 요소의 `restore_document`. 하나라도 틀리면 아무것도 바꾸지 않는다(그 셀은 로딩되지 않는다).
- 셀 문서에서는 메모리에 있거나 은퇴한 NPC ID를 건너뛰고 경고한다(메모리가 저장본보다 우선). 월드 문서에서는 같은 경우가 오류다.
- NPC의 셀은 저장된 값이 아니라 위치로 정한다(다른 격자로 나뉜 문서도 읽힌다).
- 해제: 단계·구성 요소에 알리고(`retired` false) 메모리에서 내리고 ID를 레지스트리에서 **해제**한다(은퇴가 아니다: 그 NPC는 여전히 존재한다).

**저장 배치**: 셀 문서 `systems.npc = {schema_version: 1, npcs: [NpcState.to_dict()]}`. world_state `systems.npc = {schema_version: 1, population: {npc_id: definition_id}, rosters: {roster_id: {content_version, npcs: {definition_id: npc_id}, complete}}, npcs: [...], stages: {stage_id: 문서}}`. `population`은 월드의 모든 NPC(메모리에 없는 셀의 NPC 포함: 인원 상한과 `definition_of`의 근거), `npcs`는 셀 문서에 저장되지 않는 NPC뿐이고(저장소 없는 월드·메모리 저장소의 로딩된 셀. 전용 서버에서는 보통 없어서 키가 없다), `stages`는 문서가 있을 때만 있다. NPC·명단·단계 문서가 하나도 없던 월드는 `systems.npc` 키 자체가 없다: 이 티켓 전의 저장과 같은 모양이고 그대로 읽힌다. NPC 한 명의 문서: `{schema_version: 1, npc_id, definition_id, position: [x, y, z], yaw, created_at, last_simulated_world_time, rng_seed: "<정수>", rng_state: "<정수>", components: {component_id: {schema_version, ...}}}`. world_state 스키마(4)와 셀 문서 스키마(1)는 바꾸지 않았다. 셀 문서에 있는데 `population`에 없는 NPC는 로딩할 때 `population`에 더한다(스스로 고친다).

**명단 배치(D5)**: (F-28: 생성 맵이 있는 월드에서는 정의의 집 지점이 아니라 월드 시드로 고른 생성 건물에 놓는다, §17.13. 아래는 생성 맵이 없는 월드의 규칙이고 한 번만 놓는 기록 방식은 같다.) 맵 콘텐츠(§15.3)와 같은 방식이다. `ensure_seeded(world)`가 명단의 정의마다 집 지점(`NpcRoster.spot_position`)의 셀을 `load_cell_now`로 로딩하고 `spawn_npc`로 놓고, 끝나면 로딩한 셀을 `release_cells_now`로 저장·해제한다.

- 한 번만: `seed_new_world`(새 월드, 맵 콘텐츠 뒤)와 `WorldPersistence.load_or_create`(저장된 월드를 복구한 뒤: 명단이 없던 때의 저장, 중간에 멈춘 배치). 기록에 있는 정의는 다시 놓지 않는다. 명단에 **새 정의가 더해졌으면** 이미 받은 월드에도 그 정의만 놓고 기록의 `content_version`을 지금 명단 값으로 바꾼다(2026-11-23, 개발용 명단 5 → 10명, 명단 `content_version` 2). 빠진 정의의 NPC는 남기고, 다른 변경(순서 등)은 로그만 남긴다. 저장된 월드에 배치하다 실패하면 서버 시작이 실패한다(`fatal`).
- 조립 입력: `CompositionConfig.npc_roster`가 null이면 아무도 놓지 않는다(`from_defaults()`의 기본: 테스트·도구). `GameBootstrap`은 서버를 시작할 때 테스트 맵이 있으면 `NpcRoster.load_or_null()`을 넣는다. 그래서 기존 테스트에는 NPC가 생기지 않는다.

**이 티켓의 소유 영역 밖 파일 변경**: `WorldPersistence.load_or_create`(명단 `ensure_seeded` 호출 여섯 줄), `GameBootstrap`(명단을 넣는 넉 줄), `tests/unit/server_system_seam_test.gd`(시스템 순서 목록에 `npc`). 계획(docs/13 §16.1)에 없던 파일 셋을 `scripts/domain/npc/`에 더했다: `npc_catalog.gd`, `npc_roster.gd`, `npc_stage.gd`.

**테스트**: `tests/unit/npc_state_test.gd`(출하 명단 5명의 데이터 검증, 정의·명단·설정 검증 거부, `NpcState` JSON 왕복과 잘못된 문서 거부, seed 결정성, 생성 ID의 유일·결정성과 엔진 전역 난수 무관, 메모리에 없는 셀·상한 거부, 제거한 ID의 은퇴, **5초 동안 위치·방향·RNG가 바뀌지 않음**, 위치 변경 창구의 셀 색인·거부·깨어남, 구성 요소의 생성·저장·복구·나중에 더한 구성 요소·등록되지 않은 구성 요소의 문서 보존·복구 거부 시 무변화·제거 통지, 단계의 통지 순서·틱·월드 문서), `tests/unit/npc_cell_persistence_test.gd`(P0. 셀 해제 → 재로딩 동일성과 반복 왕복, 월드 문서 왕복 두 번, 저장소 없는 월드, 오래된 셀 문서·깨진 문서, 메모리에 없는 NPC까지 세는 상한, 테스트 맵 건물 안 배치 한 번, 명단 전의 저장에 한 번, 중단된 배치 재개, **실제 파일**: 새 월드 저장 → 재시작 → 셀 해제 → 재시작에서 다섯 명이 같고 디스크의 NPC ID가 각각 한 번, 명단 전의 디스크 저장에 다음 시작 때 한 번만 배치).

**뒤 티켓이 알아야 할 것**

- P4-2(욕구): `NpcComponent` 하나(`needs`). 처음 값은 `on_created`, 구간 적분의 기준 시각은 구성 요소가 자기 문서에 둔다(`last_simulated_world_time`은 따라잡기용이고 욕구 계산의 기준이 아니다). 값이 바뀌면 `mark_npc_dirty`.
- P4-3(스케줄러): `NpcStage` 하나. 깨어난 NPC를 `on_npc_woke`에서 버킷에 넣고 `on_npc_slept`에서 뺀다. 다음 결정 시각 같은 NPC별 값은 구성 요소에, 버킷 위상 같은 전역 값은 단계의 월드 문서에 둔다. LOD는 `set_simulation_tier`로 적는다(깨어 있는 NPC의 기본은 `near`).
- P4-5a(실행기): 한 걸음마다 `resolve_movement("npc", from, to)` 뒤 `set_npc_transform`. false면 그 걸음은 없던 것이다. 이동자 종류 `npc`는 지금 벽 앞에서 멈추기만 한다(벽을 따라 미끄러지려면 `BuildingSettings.sliding_mover_kinds`에 더한다).
- P4-7(복제): `npc_entered`/`npc_left`/`npc_woke`/`npc_slept`와 `npc_ids_in_cell`, `get_npc`, `definition_of`로 공개 행을 만든다. `NpcState`의 구성 요소는 공개 대상이 아니다(D9).

### 17.2 NPC 욕구 모델(P4-2, component id `needs`)

`scripts/domain/npc/needs/`의 노드 없는 모델이다. `NpcState`·`NpcService`·`NpcComponent` 계약은 바꾸지 않았고, `ServerComposition`이 `NpcService`를 등록한 직후 `NpcNeeds` factory를 `register_component`한다. NPC 한 명마다 `NpcNeeds` 인스턴스 하나가 생기고 NPC와 같은 셀 문서에 저장된다. 네트워크 전송과 클라이언트 표시는 없다(D9).

**정의와 설정**

- `NpcNeedKind`: 변화하는 욕구 `hunger`·`thirst`·`fatigue`, 활동 `idle`·`resting`·`sleeping`(밤잠, F-6)·`working`, 범주 `normal`·`caution`·`danger`의 안정적인 ID를 정의한다. `warmth`·`hygiene`와 사회 욕구(`companionship`·`belonging`·`intimacy`·`family_contact`), 자율·성취 욕구(`autonomy`·`competence`·`purpose`·`recreation`)도 정의 ID는 있지만 Phase 4 변화율은 0이다(D13). 안전은 저장 욕구가 아니라 보이는 위협에서 얻는 파생 값이고, 의료 욕구는 건강 시스템이 정해지기 전에는 넣지 않는다.
- `NpcNeedSettings`(`data/tuning/npc_need_settings.tres`): 최대값, 범주 경계, 세 욕구의 달력 시간 변화율, 휴식 회복률, 업무 중 피로 배율, 기본 성격·능력 modifier를 가진다. `CompositionConfig.npc_needs`가 조립에 주입한다. 모든 수치는 docs/15 §17.2의 PROVISIONAL이다.
- 값의 방향은 플레이어 생존 욕구와 같다: 0이 충족, `need_max`가 최악이다. 새 NPC의 세 값은 모두 0이다.

**구간 적분과 활동**

- 매 틱 모든 NPC를 갱신하는 단계는 없다. 스케줄러/결정 코드가 필요할 때 `advance_to(world_time) -> next_boundary_world_time`을 부른다. 입력과 저장 기준은 ADR-006의 달력 초이며, 과거 시각·비유한 시각은 상태를 바꾸지 않고 `INF`를 돌려주며 NPC ID와 작업 이름을 로그에 남긴다.
- 한 활동과 modifier가 유지되는 구간의 시작 시각·시작값을 보존하고, 매 평가를 그 원점에서 절대 시각으로 투영한다. 그래서 같은 구간을 1초마다 평가한 결과와 10초마다 평가한 결과가 값뿐 아니라 저장 문서까지 같다. 활동이나 modifier를 바꾸기 전에는 옛 비율로 전환 시각까지 먼저 적분하고 새 구간을 시작한다.
- `idle`: 세 욕구가 기본 비율로 증가한다. `resting`: hunger·thirst는 계속 기본 비율로 증가하고 fatigue는 감소한다. `working`: hunger·thirst는 기본 비율, fatigue는 설정 배율만큼 빠르게 증가한다.
- 성격·능력 modifier는 NPC별 두 값의 곱으로 모든 활성 변화율에 적용한다. P4-2 기본값은 각각 1.0이라 실제 성격·능력 효과는 없다(docs/16 B). `set_rate_modifiers(personality, ability, world_time)`가 미래 결합 자리다.
- `next_category_boundary_world_time()`은 현재 활동과 modifier가 이어질 때 세 활성 욕구 가운데 가장 먼저 만날 범주 경계의 **절대 달력 시각**을 돌려준다. 더 만날 경계가 없으면 `INF`. 증가할 때 경계값은 새 범주의 시작(`>=`)이다. 감소할 때는 포함 경계 바로 아래가 새 범주이므로 값 단위 `0.000001` 뒤를 예약해 같은 시각을 반복 반환하지 않는다.

**공개 API**

| 함수 | 계약 |
|---|---|
| `value(kind) -> float`, `category(kind)` | 활성 세 욕구의 값/범주. 정의만 있는 0-rate 욕구는 값 0, `normal`이고 `is_simulated(kind)`가 false다 |
| `advance_to(world_time) -> float` | 해당 절대 달력 시각까지 적분하고 다음 범주 경계 시각을 반환한다 |
| `set_activity(activity, world_time) -> ActionResult` | 이전 활동을 전환 시각까지 적분한 뒤 `idle`/`resting`/`working`으로 바꾼다 |
| `set_rate_modifiers(personality, ability, world_time) -> ActionResult` | 이전 비율을 전환 시각까지 적분한 뒤 두 modifier를 바꾼다 |
| `satisfy(kind, amount, source) -> ActionResult` | 붙어 있는 월드의 현재 달력 시각까지 먼저 적분하고 활성 욕구 하나를 0 아래로 가지 않게 줄인다. 성공 event에 `npc_id`, `need`, `source`, 요청량·실제 적용량·새 값·범주·달력 시각을 담는다 |
| `next_category_boundary_world_time() -> float` | 현재 상태에서 다음 평가를 예약할 수 있는 절대 달력 시각 |

`satisfy`는 활성 세 욕구만 받는다. 양은 유한한 양수, source는 공백이 아닌 1~128자다. 이미 0인 욕구도 성공하되 `applied_amount = 0`이며 아이템 소비 여부는 이 API 바깥 행동의 서버 규칙이 정한다. source는 사건 근거로만 돌려주고 욕구 문서에는 저장하지 않는다.

**저장**

구성 요소 문서 schema 2의 필드는 schema 1과 같지만, `values`·두 modifier·두 시각·`rate_segment_start_values`·`rate_segment_rates_per_world_sec`의 모든 float는 IEEE-754 64비트 8바이트를 base64 문자열로 저장한다. 단위는 계속 욕구 값, 달력 초, 욕구 값/달력 초다. Godot 4.7.2 JSON 파서가 0.1 미만의 긴 소수와 지수 표기를 끝 비트까지 읽지 못하므로 숫자 단위를 바꿔 일부 값만 피하지 않고 구성 요소의 결정론 상태 전체를 손실 없이 보존한다. schema 1의 숫자 문서도 읽으며 다음 저장부터 schema 2가 된다. `last_updated_world_time`은 마지막 평가 시각이고 `rate_segment_*`가 주기 독립 적분의 실제 원점이다. 복구는 값 범위, 활동, modifier, 두 시각의 순서와 “저장된 구간 원점·비율로 계산한 값 = 저장된 현재값”을 먼저 검증한다. 하나라도 틀리면 P4-1 계약대로 그 문서의 NPC를 로딩하지 않는다. 비율도 구간에 저장하므로 튜닝 파일의 수치가 바뀌어도 기존 저장은 깨지지 않고 이미 시작된 구간의 과거도 다시 쓰이지 않는다. 새 설정 비율은 다음 활동/modifier 전환부터 적용된다.

`advance_to`, 활동/modifier 전환, 실제 `satisfy`로 저장 문서가 바뀌면 붙어 있는 `NpcService.mark_npc_dirty(npc_id)`를 부른다. 이 호출은 셀 저장 캐시의 revision을 올려 강제 종료 복구에서 변화가 빠지지 않게 한다.

**테스트**: `tests/unit/npc_needs_test.gd`가 출하 설정/0-rate 정의, 조립 등록과 처음 값, 1초 대 10초 적분·저장 문서 동일성, 휴식/업무 비율, 다음 경계 절대 시각, `satisfy` 검증·event·dirty 표시, schema 2의 bit-exact JSON 왕복, schema 1 호환, JSON-safe 저장/복구와 잘못된 구성 요소 문서의 원자적 거부를 검사한다. `tests/unit/npc_save_roundtrip_test.gd`는 실제로 작동시킨 NPC의 모든 현재 저장 구성 요소 문서를 full-precision JSON 왕복해 float 비트를 비교한다.

### 17.3 NPC AI 스케줄러(P4-3, 단계 `scheduler`, 구성 요소 `schedule`)

NPC가 **언제** 생각하는지만 정한다. **무엇을** 정하는지는 주입받는 결정 함수(`NpcDecider`, P4-4)의 몫이고, 그 전에는 "결정 없음"이라 NPC는 여전히 서 있다. 이동·경로(P4-5a)와 복제(P4-7)는 만들지 않았다. 프로토콜·`PROTOCOL_VERSION`은 바꾸지 않았다. `NpcState`·`NpcService`·`NpcComponent`·`NpcStage`(P4-1)는 고치지 않았다. 수치는 전부 PROVISIONAL(docs/15 §17.3, docs/13 §16.4)이다.

**갱신 종류와 주기(AGENTS.md §6, §7)**: 종류마다 주기와 예산이 따로 있고, 이 티켓이 만든 것은 앞의 둘이다.

| 종류 | 누가 | 주기·예산 | 스케줄러와의 접점 |
|---|---|---|---|
| 행동 재평가(결정) | `NpcScheduler` → `NpcDecider.decide` | near 2초 / far 10초, 버킷 10개, 틱당 결정 상한 2 | 이 절 |
| LOD 단계 판정 | `NpcScheduler` | 0.5초(버킷으로 나눔) | `NpcService.set_simulation_tier` |
| 욕구 평가 | P4-2 구성 요소(구간 적분) | 매 틱 하지 않는다: 결정 때 따라잡고, 다음 범주 경계 시각을 예약 | `schedule_interrupt_world(world, npc_id, reason, 남은 달력 초)` |
| 경로 계획·이동 | P4-5a 실행기(다른 단계) | 실행기의 FIFO·노드 예산·매 틱 걸음(docs/13 §16.4) | 행동 완료·실패 때 `request_interrupt(npc_id, reason)` |
| 복제 | P4-7 `NpcNet` | 스냅샷 5Hz, 라벨 변화는 이벤트 | 없음(단계 값은 `NpcState.simulation_tier`로 읽는다) |

**파일(`scripts/domain/npc/scheduling/`, 노드 없음)**

| 구성 요소 | 계약 |
|---|---|
| `NpcScheduleSettings` (`data/tuning/npc_schedule_settings.tres`) | `decision_near_period_sec`(2.0), `decision_far_period_sec`(10.0, near 이상), `decision_bucket_count`(10), `max_decisions_per_tick`(2), `near_radius_m`(30), `near_exit_margin_m`(5), `tier_period_sec`(0.5). 주기는 전부 행동 시간(실제 초, D10). `validate()` |
| `NpcDecider` | 결정 함수의 자리. `decide(world, npcs, npc, reasons, scheduler)`: 그 NPC의 차례다. `reasons`는 중복 없는 사유 목록으로, 주기가 돌아왔으면 `"period"`(`REASON_PERIOD`)가 맨 앞, 그 뒤로 때가 된 인터럽트가 오래된 순서(같으면 이름순)다. NPC당 틱에 많아야 한 번 불린다. 난수는 `npc.rng`만. 기본 클래스는 아무것도 하지 않는다. `on_attached(scheduler)`: 스케줄러에 꽂힐 때(약한 참조만 쥔다) |
| `NpcScheduleComponent` (`schedule`) | NPC 한 명의 일정. 문서 `{schema_version: 1, next_decision_at_usec: 정수(-1 = 아직 일정 없음), tier: "near"/"far", interrupts: {사유: 정수 시각}}`. 인터럽트는 NPC당 16개까지. `restore_document`가 모양·범위·사유 이름을 검증한다. 스케줄러만 고친다 |
| `NpcScheduler` (`NpcStage`, `scheduler`) | 아래 |

**조립**: `ServerComposition`의 NPC 등록 바로 뒤 한 줄 `NpcScheduler.install(npcs, config.npc_schedule, config.npc_decider)`이 구성 요소 `schedule`과 단계 `scheduler`를 함께 넣고 단계를 돌려준다(실패하면 null). `CompositionConfig`에 필드 둘: `npc_schedule`(`from_defaults()`가 읽고 `validate()`가 검사), `npc_decider`(기본 null = 결정 없음. 테스트가 기록용 결정 함수를 넣는 자리이고, P4-4가 실제 것을 넣는다). 그래서 **기본 조립의 모든 NPC는 `schedule` 구성 요소를 갖고**, 깨어 있으면 차례가 돈다.

**스케줄 시계**: 단계는 자기 시계를 **정수 마이크로초**로 가진다(`clock_usec()`). 틱마다 행동 delta를 마이크로초로 반올림해 더한다(1/60초 = 16667µs). 월드 시계가 멈추면(두 delta 0) 같이 멈춘다. NPC의 다음 결정 시각·인터럽트 시각은 전부 이 시계의 값이다. `WorldClock.action_time_sec`(float)을 쓰지 않는 이유: 저장을 거친 float 비교는 경계에서 한 틱 어긋날 수 있고, 정수는 저장·복구에서 값이 그대로다(D11). 시계는 **처음으로 NPC에게 일정을 줄 때** 돌기 시작한다: NPC가 한 번도 없던 월드는 이 단계의 문서를 저장하지 않는다(P4-1의 "NPC 전 저장과 같은 모양" 유지).

**버킷과 주기**: 주기를 `decision_bucket_count`칸으로 나눈다. NPC의 버킷은 **ID 번호를 버킷 수로 나눈 나머지**다(`bucket_of`. 저장할 상태가 없고 어느 실행에서나 같다. 차례로 만든 NPC는 차례로 다른 버킷에 든다). 주기적 차례는 시계 시각 `k × 주기 + 버킷 × (주기 ÷ 버킷 수)`에 온다(주기는 그 NPC의 단계 것). 차례를 처리하면 다음 차례는 "지금보다 뒤의 첫 격자 시각"이다: 긴 틱이나 잠든 동안 놓친 주기는 **한 번만** 따라잡는다(몰아서 여러 번 하지 않는다). 그래서 60Hz·20Hz·10Hz 어느 틱 길이로 돌려도 NPC마다 차례 수가 같다.

- `core/BucketScheduler`는 **쓰지 않았다.** 그 클래스의 위상(`_elapsed`·`_cursor`·`_next_bucket`)은 비공개 float 누적이라 API로 저장하거나 복구할 수 없고(P2-31 좀비가 저장을 사이에 두면 달라지는 이유), 이 티켓의 요구가 바로 그것이다. 위 격자는 같은 분산(버킷마다 주기에 한 번, 한 호출에 한 번)을 정수 시계에서 계산한다. `BucketScheduler`에 위상 조회·복구 API를 더해 갈아 끼우는 길은 계약 변경 제안으로 남긴다(notes).

**한 틱의 처리**: 처리할 것이 없는 틱은 정수 비교 몇 번으로 끝난다("가장 이른 할 일 시각" 하나를 들고 있다. `scan_count`가 실제로 NPC를 훑은 틱 수다). 할 일이 있는 틱은 깨어 있는 NPC를 훑어 때가 된 것을 모으고 정렬한다.

1. 인터럽트가 때가 된 NPC가 먼저다(가장 오래 기다린 것부터), 그 뒤가 주기적 차례다(가장 많이 밀린 것부터). 같으면 NPC ID 순.
2. 앞에서부터 `max_decisions_per_tick`명만 처리한다. 인터럽트도 이 상한 안에서 센다(docs/13 §16.4 "상한 안에서"). 못 들어간 NPC는 그대로 "때가 된 채" 남아 다음 틱에 다시 줄을 선다(`last_deferred_count`). 따로 저장할 대기열이 없다: 다음 결정 시각이 과거인 것이 곧 대기다.
3. 처리되는 NPC는 때가 된 사유를 **전부** 한 번의 결정으로 받는다(주기 + 인터럽트 여럿). NPC당 틱에 한 번이다: 결정 도중에 요청한 인터럽트(자기 것 포함)는 다음 틱에 처리된다.

**인터럽트(이벤트 큐)**: 긴급 사건은 주기를 기다리지 않는다.

| 함수 | 계약 |
|---|---|
| `request_interrupt(npc_id, reason) -> bool` | 다음 틱에 결정. 같은 사유를 다시 요청해도 하나다(먼저 요청한 시각 유지) |
| `schedule_interrupt(npc_id, reason, delay_action_sec) -> bool` | 행동 시간으로 `delay`초 뒤에 결정(0 이상, 1e9 이하). 사유 하나에 타이머 하나: 다시 부르면 옮긴다 |
| `schedule_interrupt_world(world, npc_id, reason, delay_world_sec) -> bool` | 같은 것을 달력 초로. 부르는 순간의 `WorldClock.time_scale`로 행동 시간으로 바꾼다(뒤에 배율이 바뀌어도 타이머는 그대로) |
| `cancel_interrupt(npc_id, reason) -> bool` | 기다리는 인터럽트를 지운다 |

- 거부(false, 아무 변화 없음): 깨어 있지 않은 NPC(메모리에 없거나 얼어 있음: 언 NPC는 아무것도 듣지 않는다, D4), 사유 이름이 snake_case가 아니거나 `"period"`, NPC당 16개 초과(`refused_request_count`, 경고 로그).
- 인터럽트는 NPC와 함께 저장된다. 잠든 NPC가 갖고 있던 타이머는 그대로 남아 깨어난 틱에 때가 지나 있으면 처리된다.

**LOD 단계**: 깨어 있는 NPC마다 `tier_period_sec`(버킷으로 나뉜 시각)에 가장 가까운 접속 플레이어와의 거리를 다시 본다. `near_radius_m` 이내면 `near`, `near_radius_m + near_exit_margin_m` 밖이면 `far`, 그 사이면 지금 단계 그대로(경계에서 흔들리지 않게). `NpcService.set_simulation_tier`로 적는다. `far`가 `near`로 바뀌면 다음 결정 시각을 near 격자의 다음 칸으로 당긴다(far 주기를 다 기다리지 않는다). `near`가 `far`로 바뀌면 잡혀 있던 차례는 그대로 두고 그 뒤부터 far 격자다.

- 처음 일정을 받는 NPC(새로 생겼거나, 스케줄러가 없던 때 저장됨)는 깨어나는 순간의 거리로 단계를 정하고 첫 차례를 자기 버킷의 다음 칸으로 받는다.
- 일정이 있는 NPC가 깨어나면(셀이 다시 ACTIVE, 또는 재시작 뒤) **저장된 단계와 시각을 그대로 이어받는다.** 그 자리에서 단계를 다시 재지 않는다: 재면 "끊지 않은 실행"과 "저장 → 재시작 → 복구한 실행"이 어긋난다. 다음 단계 판정 칸(0.5초 안)이 바로잡는다. 다음 결정 시각이 지나 있으면 깨어난 틱에(상한 안에서) 차례가 온다.
- ACTIVE 셀의 NPC만 돈다(D4). 잠든 NPC는 일정까지 그대로 멈춘다.

**저장(D11)**: NPC별 값은 구성 요소 `schedule`(그 NPC가 서 있는 셀 문서)에, 단계의 값은 world_state `systems.npc.stages.scheduler = {schema_version: 1, clock_usec: 정수}`에 있다. 버킷은 ID에서 나오므로 "버킷 위상"은 시계 값 하나다. 실행 중에만 있는 것(깨어 있는 NPC 목록, 가장 이른 시각, 진단값)은 저장하지 않고 깨어날 때 다시 만든다. 다음 결정 시각이 시계보다 한 주기 넘게 앞서 있으면(시계 문서를 잃은 저장, 주기를 줄인 설정) 깨어날 때 다음 격자 칸으로 다시 잡는다. 결정·인터럽트·단계 변화마다 `mark_npc_dirty`를 부른다.

**진단값**: `last_decision_count`(이번 틱 결정 수), `last_interrupt_count`(그중 인터럽트 사유가 있던 것), `last_deferred_count`(상한에 밀린 수), `total_decision_count`, `total_interrupt_count`, `peak_decisions_per_tick`, `near_count`·`far_count`(단계별 NPC 수), `scan_count`, `tier_check_count`, `refused_request_count`, `last_step_usec`(이 단계의 처리 시간, 결정 함수 포함), `diagnostics()`(위의 사전), `schedule_info(npc_id)`(디버그 오버레이용: 단계, 버킷, 다음 차례까지 초, 기다리는 인터럽트), `tier_of`, `bucket_of`, `next_decision_in_sec`, `clock_usec`. NPC 단계 전체의 시간은 P4-1의 `NpcService.last_step_msec`이다.

**테스트**: `tests/unit/npc_scheduler_test.gd`(P1, 13개). 출하 설정이 docs/13 §16.4의 예산과 같고 잘못된 값은 거부, 기본 조립의 NPC가 일정을 갖고 결정 없이 서 있음, **틱 길이(60·20·10Hz)와 무관하게 주기마다 한 번**과 버킷 분산, **상한**(한 버킷에 다섯: 2·2·1로 나뉘고 아무도 빠지지 않음, 여러 주기를 넘긴 긴 틱에도 한 번씩), **인터럽트**(다음 틱에 처리, 주기적 차례는 제자리, 사유 병합, 결정 중 요청은 다음 틱, 주기와 겹치면 한 번, 거부 넷), 상한이 찼을 때 인터럽트 우선과 기다린 순서, **타이머**(행동·달력 시간, 옮기기, 취소, 16개 상한), **거리에 따른 단계 변화**와 여유 구간, **잠든 셀·멈춘 월드에서 결정 없음**(훑지도 않음), 할 일 없는 틱은 훑지 않음(`scan_count` = 결정 수), **연속 실행과 저장 → 재시작 → 복구 실행의 결정 기록 일치**(600틱 대본: 플레이어가 멀어졌다 돌아와 NPC가 far·잠듦·메모리 해제를 거치고, 인터럽트·타이머가 틱 전후에 요청됨. 저장 시점 넷, 문서는 JSON을 거침. 결정 기록 전체, 끝의 일정 문서, 시계가 같아야 한다), 저장 모양과 깨진 문서 거부·스케줄러 전의 저장·시계를 잃은 저장, 측정(25명, 경고만). "NPC 문서가 시간이 지나도 같다"를 비교하던 다른 테스트 세 군데(`npc_state_test.gd`의 5초 정지 비교, `npc_cell_persistence_test.gd`의 `_saved()`, `npc_mind_test.gd`의 셀 왕복 비교)는 `schedule` 슬롯만 빼고 비교하도록 고쳤다(일정은 시간이 가면 바뀌는 것이 맞고, 저장·복구 동일성은 위 테스트가 본다).

**뒤 티켓이 알아야 할 것**

- P4-4(행동 선택): `NpcDecider`를 상속해 `decide`를 채우고, 조립에서 `config.npc_decider` 자리에 넣거나 `install`이 돌려준 단계에 `set_decider`를 부른다. `reasons`로 하드 인터럽트(예: `saw_zombie`)와 주기적 재평가를 구분한다. 욕구의 다음 범주 경계는 결정 끝에 `scheduler.schedule_interrupt_world(world, npc_id, "need_...", 경계까지 달력 초)`로 예약한다(같은 사유는 덮어쓴다). 결정이 `near` 2초·`far` 10초보다 빨리 필요하면 인터럽트를 쓴다: 주기를 줄이지 않는다. 결정 함수의 저장 상태(현재 행동, 최소 지속 시간)는 P4-4의 구성 요소에 둔다.
- P4-5a(실행기): 스케줄러 **뒤에** `add_stage`한다(결정한 틱에 바로 실행을 시작할 수 있다). 행동 완료·실패·경로 실패는 `request_interrupt(npc_id, "action_done" 같은 사유)`: 다음 틱에(상한 안에서) 재평가된다. 스케줄러 참조는 조립에서 `install`의 반환값을 넘겨받는다. 좀비 목격 같은 감지를 누가 하든(P4-4의 주기적 확인, 또는 별도 감지 단계) 같은 함수를 부른다.
- P4-7·P4-8: `NpcState.simulation_tier`와 `schedule_info(npc_id)`를 읽는다. 일정은 공개 정보가 아니다(D9).
- P4-Z: 측정에는 `last_step_usec`·`NpcService.last_step_msec`·`peak_decisions_per_tick`·`last_deferred_count`를 쓴다. 예산을 넘으면 먼저 `decision_far_period_sec`와 `max_decisions_per_tick`을 조정한다(docs/13 §16.4).

### 17.4 NPC 감정·기억·관계 데이터(P4-6, component id `emotions`·`memories`·`relationships`)

행동 선택이나 사회 행동이 아니라 **서버 데이터와 저장 경로만** 만든다. `ServerComposition`이 P4-1의 `NpcService`를 등록한 바로 뒤 세 `NpcComponent` factory를 등록한다. 새 RPC·전송 데이터가 없으므로 `PROTOCOL_VERSION`은 바꾸지 않았다. 감정·기억·관계는 P4-7의 공개 행에도 들어가지 않는다(D9).

**설정(`NpcMindSettings`, `data/tuning/npc_mind_settings.tres`)**: 감정 공통 반감기 `emotion_half_life_world_sec`, 새 기억에 복사하는 기본 반감기 `memory_half_life_world_sec`, NPC 한 명의 기억 상한 `max_memories`. 셋 모두 `CompositionConfig.npc_mind`를 거쳐 조립되며 유한한 양수/1 이상의 값인지 시작 전에 검사한다. 현재 값은 전부 PROVISIONAL(docs/15 §17.4)이다.

**감정(`NpcEmotions`, schema 1)**

- docs/05 §5의 축 13개를 이름 그대로 가진다: `happiness`, `sadness`, `anger`, `fear`, `disgust`, `surprise`, `loneliness`, `shame`, `guilt`, `jealousy`, `hope`, `grief`, `frustration`. 각 값은 0~1이고 복수 축이 동시에 존재한다.
- 저장값은 `{stored_at_world_time, values: {축: 값}}`. 매 틱 갱신하지 않는다. 조회 `value_at(axis, t)`는 `saved_value * 0.5^((t-stored_at)/half_life)`를 계산만 하고 저장값을 바꾸지 않는다. `emotion_values_at(t)`가 13축을 한 번에 돌려준다.
- `apply_emotion(axis, delta, world_time)`은 먼저 그 시각까지 13축을 한 번 지연 계산한 뒤 지정 축에 delta를 더하고 0~1로 제한한다. 축·유한한 값·시간 역행을 검사하고, 저장값이 바뀌면 `NpcService.mark_npc_dirty`를 부른다. 감정이 행동을 자동 결정하지는 않는다.

**기억(`NpcMemory`, `NpcMemoryStore`, schema 1)**

- 한 기억은 `memory_id`, `event_id`, `event_type`, 참여자 행(`entity_id`, 역할 `actor`/`target`/`witness`/`helper`), `location`, `event_world_time`, 관찰 신뢰도(`direct`/`witnessed`/`reported`), `importance`, `emotional_intensity`, `repetition_count`, `interpretation_tags`, `strength`, `strength_stored_at`, `decay_half_life_world_sec`, `long_term`을 저장한다. 중요도·감정 강도·강도는 0~1이다.
- `record_memory(...)`가 모든 입력을 검사하고 기록한다. 빈 `event_id`는 월드의 저장되는 `EntityIdGenerator`에서 `event_<번호>`를 발급한다. 기억도 같은 발급기에서 `memory_<번호>`를 받는다. 이 ID들은 셀 재로딩·서버 재시작 뒤 재사용되지 않지만, 사건 원장(`WorldEvent`)은 Phase 5라 지금은 만들지 않는다.
- 같은 `event_id`가 이미 있으면 새 기억을 늘리지 않는다. 사건 종류·장소·사건 시각이 다르면 충돌로 거부한다. 같으면 참여자와 해석 태그를 합치고 반복 횟수를 1 늘리며, 중요도·감정 강도·현재 강도·반감기·관찰 신뢰도는 더 강한 쪽, `long_term`은 OR로 합친다(`direct > witnessed > reported`).
- `strength_at(memory_id, t)`는 저장 시각에서 반감기 감쇠를 계산만 한다. 매 틱 작업은 없다.
- 상한에 닿으면 `long_term`이 아닌 기억 중 중요도가 가장 낮은 것을 후보로 고른다. 동률은 현재 감쇠 강도, 오래된 사건 시각, ID 순으로 결정한다. 새 기억도 비교 대상이라 기존 최저보다 덜 중요하거나 같은 중요도·강도면 새 기억 자체를 남기지 않는다. `long_term` 기억은 축출되지 않지만 강도는 계속 감쇠한다. 전부 보호된 경우 새 기억을 거부한다.
- 저장 문서는 `{memories: [NpcMemory...]}`이며 ID 순으로 쓴다. 복구는 상한, 행 모양, 중복 `memory_id`/`event_id`를 전부 검사한 뒤 한 번에 적용한다. 조회는 방어 복사본을 돌려줘 dirty 표시를 우회한 변경을 막는다.

**관계(`RelationshipState`, `RelationshipStore`, schema 1)**

- docs/14 §3의 필드 전부: `source_entity_id`, `target_entity_id`, `trust`, `liking`, `respect`, `fear`, `resentment`, `attraction`, `jealousy`, `dependence`, `status`, `last_interaction_time`. 축 여덟은 독립적인 0~1 값이다. 대상은 `npc_<번호>` 또는 `player_<번호>`이고 자기 자신은 대상이 될 수 없다.
- 한 `relationships` 구성 요소는 바깥 `NpcState`의 NPC가 source인 레코드만 소유한다. `put_relationship(state)`는 source가 소유 NPC인지와 모든 필드를 검사하고 target별로 넣거나 바꾼다. A→B는 A의 구성 요소, B→A는 B의 구성 요소에 있어 서로 영향을 주지 않는다.
- `status`는 받은 snake_case 값을 그대로 저장할 뿐 점수로 만들거나 바꾸지 않는다. 상태 전이·점수 변화식·상호 동의 규칙은 Phase 5다. `relationship(target)`은 방어 복사본을 돌려준다.
- 저장 문서는 `{owner_npc_id, relationships: [RelationshipState...]}`이고 target ID 순이다. 내부 source와 owner가 다른 문서는 거부한다. 바깥 NPC와 중복 owner가 어긋난 옛/손상 문서는 바깥 NPC를 기준으로 source를 복구하고 경고한 뒤 dirty로 표시한다.

**저장·테스트**: 세 구성 요소 모두 값이 바뀔 때 `mark_npc_dirty`를 부르며 P4-1의 셀 문서 `systems.npc.npcs[].components` 안에 저장된다. `npc_mind_test.gd`가 13축/반감기 지연 계산, 동일 사건 통합, 중요도 축출·장기 보호, ID 발급과 감정·기억 셀 해제→재로딩을 검증한다. `relationship_store_test.gd`가 전체 필드 JSON 왕복, A→B/B→A 분리, NPC/player 대상, status 비자동 변경과 셀 왕복을 검증한다. P4-5b가 아직 없으므로 배고픔 해소·도주 행동과의 연결은 그 티켓에서 이 공개 API를 호출한다.

### 17.5 NPC 복제·관심 범위·정보 공개(P4-7, NetModule `NpcNet`)

NPC 서버 상태는 `NpcService`가 계속 최종 권한을 가진다. `NpcNetModule`은 서버→클라이언트 공개 복제만 하며 클라이언트→서버 RPC가 없다. `ServerComposition.install_net_modules`가 `InterestNet` 뒤에 서버와 클라이언트 모두 같은 이름 `NpcNet`으로 등록한다. `CompositionConfig.npc_net`은 `NpcNetSettings`를 들고 기본 리소스는 `data/tuning/npc_net_settings.tres`다. 새 모듈·접속 조각·RPC 때문에 `BuildInfo.PROTOCOL_VERSION`은 **15 → 16**이다.

#### 정보 공개 경계(D9, docs/00 ADR-009)

`NpcNetProtocol`이 서버가 내보낼 수 있는 필드를 화이트리스트로 복사한다. 접속 조각과 `npc_entered`의 전체 공개 행은 다음 일곱 값뿐이다.

`[npc_id, name, appearance, position, yaw, action_label_index, posture_index]`

- `name`은 `NpcDefinition.display_name`, `appearance`는 같은 정의의 `{slot_id: option_id}` 선택지다. 정의 ID는 보내지 않는다.
- 행동 라벨의 전선 목록은 `idle`, `walk`, `eat`, `sleep`, `work`, `flee`다. P4-7 기본 출처는 `idle`이고, 서버의 읽기 전용 함수 `(NpcState) -> String` 하나를 `set_action_label_source`로 주입할 수 있다. P4-4 뒤에는 이 함수만 실제 행동을 읽도록 연결한다. 목록 밖 값은 기록하고 `idle`로 가린다.
- 자세는 플레이어와 같은 `standing`, `prone`, `resting` 형식을 쓰지만, NPC 자세 모델이 아직 없어서 P4-7 서버는 `standing`만 보낸다.
- **욕구, 감정, 기억, 관계, 성격, 능력, 목표, RNG, 구성 요소 문서, `definition_id`는 어느 행과 이벤트에도 없다.** `NpcState`와 `NpcDefinition`에 필드가 늘어도 프로토콜 화이트리스트를 일부러 바꾸지 않으면 전선에 들어가지 않는다.
- 클라이언트는 전체 행·이벤트의 값과 키 개수를 검사한다. 알려지지 않은 필드가 하나라도 있으면 그 자료를 버린다.

#### 접속자별 관심 흐름과 메시지

접속자마다 `PeerStream` 하나를 둔다. 흐름에는 그 클라이언트가 아는 NPC ID 집합, 마지막으로 보낸 행동 라벨, 자기 전용 이벤트 순번, 보내지 않은 이벤트가 있다. NPC가 공개되는 조건은 `network.is_cell_of_interest(peer_id, cell_id)` / `network.peers_interested_in(cell_id)`뿐이다. 클라이언트 위치·셀 주장은 받지 않는다.

| 방향 | RPC / 접속 조각 | 채널 | 내용 |
|---|---|---|---|
| S→C | `modules.NpcNet = {tick, event_sequence, rows}` | 접속 응답 ch0 reliable | 접속자의 관심 셀에 있는 NPC 전체 공개 행과 그 접속자 이벤트 흐름의 시작점 |
| S→C | `_rpc_npc_events(tick, first_sequence, events)` | ch0 reliable | `npc_entered`(전체 공개 행), `npc_left`(ID), `npc_action_changed`(ID·새 공개 행동 라벨). 접속자별 순번이라 구멍이 없어야 한다 |
| S→C | `_rpc_npc_snapshot(tick, rows)` | ch2 unreliable ordered | 기본 5Hz. 행은 `[npc_id, position, yaw]`뿐이다. 이름·외형을 매번 반복하지 않는다 |

관심 셀 대조는 **스냅샷 틱에만** 한다. 그때 메모리의 NPC를 셀별 관심 peer와 대조해 처음 보이면 `npc_entered`, 더는 관심 셀에 없거나 메모리에서 내려갔으면 `npc_left`, 알려진 NPC의 주입된 행동 라벨이 바뀌었으면 `npc_action_changed`를 큐에 넣는다. 같은 틱에는 reliable 이벤트를 먼저 보내고 위치 스냅샷을 나중에 보낸다. 따라서 셀 경계·셀 로딩/해제·서버의 `NpcService.set_npc_transform` 이동은 최대 스냅샷 한 주기 뒤 반영된다. 예외 하나: 월드에서 아주 없어진 NPC(`NpcService.npc_left`의 `retired`: 좀비로 일어남, 시체 제거)의 `npc_left`는 그 틱에 바로 보낸다(zombie-smooth, 2026-12-21). 그래서 누운 몸이 좀비 생성 바로 뒤에 사라진다. 스냅샷은 미러에 없는 NPC를 새로 만들지 않으므로 늦은 ch2 자료가 `npc_left` 뒤 NPC를 되살리지 못한다.

`ClientNpcState`는 공개 행만 보관하는 비권한 미러다. 접속 조각과 ch0 진입/이탈 이벤트만 구성원을 더하고 뺀다. ch2는 이미 아는 NPC의 위치·방향만 바꾸며, ch0 행동 이벤트는 관찰 가능한 라벨만 바꾼다. 잘못된 자료, 낡은 틱, 이벤트 순번 구멍은 각각 진단값에 남는다.

#### 임시 표시

`NpcVisuals`는 NPC 몸체를 설정 색의 캡슐 하나와 `MultiMeshInstance3D` 하나로 묶어 그린다. 위치·방향·공개 자세는 미러를 따른다. 이름표는 묶을 수 없으므로 NPC마다 billboard `Label3D` 하나를 두고 공개 이름(개발 명단은 한국어)을 표시한다. `ClientView`는 `%Npcs` 루트와 `ClientNpcState.changed`만 연결한다. 크기·색·이름표 값은 `ClientPresentationSettings`에 있다.

#### 테스트

- 순수 테스트는 전체 공개 행과 위치 행의 왕복, 키 개수, 잘못된 자료 거부, 신뢰 이벤트만 미러 구성원을 바꾸는 것, 행동 라벨 이벤트, 비공개 키·표식 값 부재, MultiMesh 몸체 수와 한국어 이름표를 검사한다.
- 실제 ENet 통합 테스트는 두 클라이언트가 같은 NPC 공개 행을 받고, 주입된 행동 라벨 변화(ch0)와 `set_npc_transform` 이동(ch2)을 같이 보며, NPC가 관심 셀 밖으로 옮겨지면 둘 다 `npc_left`로 지우는 것을 `NetTestCluster.wait_ticks`로 검사한다. 서버 구성 요소의 비밀 표식·정의 ID·배경 태그가 실제 접속 조각 배열에 없음을 같이 검사한다.
- 임시 수치와 실제 창·대역폭에서 확인하지 못한 항목은 docs/15 §17.5에 있다.

### 17.6 NPC 행동 선택(P4-4, 구성 요소 `decision`, 단계 `threat_sensor`)

NPC가 **무엇을** 할지 정한다(docs/05 §9·§10): 하드 인터럽트 → 정규화된 Utility 선택 → 제한된 상태 머신. **언제** 생각하는지는 스케줄러(§17.3)가, 고른 행동을 **어떻게** 해내는지는 실행기(P4-5a·P4-5b, 아래 "실행기 계약")가 맡는다. 이 티켓은 이동·경로·예약·욕구 감소·인벤토리를 만들지 않았다. 프로토콜과 `PROTOCOL_VERSION`은 바꾸지 않았다. `scripts/domain/npc/`의 다른 티켓 파일(P4-1·P4-2·P4-3·P4-6)은 고치지 않았다. 수치는 전부 PROVISIONAL(docs/15 §17.6)이다.

**실행기가 없으면 아무것도 정하지 않는다.** 기본 조립은 결정 함수를 꽂아 두지만 실행기(`NpcUtilityDecider.set_executor`)는 P4-5a가 넣는다. 그 전에는 NPC가 여전히 서 있고 `decision` 문서도 변하지 않는다(행동을 고르고도 해낼 수 없는 상태를 만들지 않으려는 것).

**파일(`scripts/domain/npc/decision/`, 노드 없음)**

| 구성 요소 | 계약 |
|---|---|
| `NpcActionDefinition` (Resource, `resources/definitions/npc_actions/<id>.tres`) | 후보 행동 하나. `action_id`(snake_case, 32자 이하, 저장 키), 보이는 라벨 둘(`observable_label`: 수행 중, `navigate_label`: 가는 중. `idle`·`walk`·`eat`·`sleep`·`work`·`flee` 중 하나), `selectable`(false면 Utility 후보가 아님: 도주), `fixed_priority`(동점 해소), 항 데이터(`base_priority`, `need_kind`·`need_weight`·`min_need_urgency`, `personality_traits`·`personality_weight`, `active_from_hour`·`active_until_hour`·`environment_weight`, `relationship_weight`·`memory_weight`), 선행조건(`requires_job`, `blocked_by_danger_need`), `min_duration_sec`, `retry_cooldown_sec`(둘 다 -1이면 설정 기본값). `validate()` |
| `NpcActionCatalog` | `action_id`로 찾는 목록. `load_directory()`, `action_ids()`(정렬: 후보를 보는 순서) |
| `NpcDecisionSettings` (`data/tuning/npc_decision_settings.tres`) | `min_action_score`, `current_action_bonus`, `score_jitter`, `fallback_action_id`, `default_min_duration_sec`, `recover_cooldown_sec`, `retry_cooldown_sec`·`retry_cooldown_max_sec`, `flee_action_id`, `threat_sight_range_m`, `threat_check_period_sec`, `day_length_world_sec`, `record_capacity`, `record_top_candidates`. `validate()`, `validate_against(actions)` |
| `NpcUtilityScorer` | 합산식(아래). 순수 함수 |
| `NpcDecisionState` | 상태 일곱과 허용 전이 표 |
| `NpcDecisionComponent` (`decision`) | NPC 한 명의 결정 상태(저장). 결정 기록 링(저장 안 함). `label()`, 정적 `label_of(npc)` |
| `NpcUtilityDecider` (`NpcDecider`) | 결정 함수. `install(npcs, scheduler)`, `set_executor(executor)`, `scheduler()`, `threat_sensor()`, 신호 `decided(npc_id, record)`, 진단값(`decision_count`, `evaluation_count`, `failure_count`, `hard_interrupt_count`) |
| `NpcThreatSense` / `NpcThreatSensor` (`NpcStage`, `threat_sensor`) | 좀비 시야 판정 / 결정 사이에 위협을 알아채는 단계 |
| `NpcActionExecutor` | 실행기 계약의 기본 클래스(아무것도 실행하지 않는다) |

**결정 한 번의 순서(`NpcUtilityDecider.decide`)**

1. 욕구를 지금 시각으로 따라잡는다(`NpcNeeds.advance_to`).
2. 실행기 보고 처리: 사유에 `action_arrived`(Navigate → Perform), `action_done`(→ Idle, 그 행동의 연속 실패 횟수 지움), `action_failed_<code>`(→ Interrupt → Recover)가 있으면 반영한다. 저장 상태는 "행동 중"인데 실행기가 `is_running()`에 false를 답하면 `executor_lost` 실패로 처리한다.
3. 하드 인터럽트: 보이는 좀비가 있으면(아래) 지금 하는 일을 취소하고 도주 행동을 시작한다. 이미 도주 중이면 그대로 두고, 도주 행동이 재시도 쿨다운 중이면 평소 선택으로 넘어간다.
4. Recover 중이고 쿨다운이 남았으면 아무것도 고르지 않는다.
5. 최소 지속 시간: 진행 중인 행동이 시작된 지 `min_duration_sec`이 안 됐으면 후보를 보지 않고 유지한다(하드 인터럽트와 실행기 보고는 이 제한을 받지 않는다).
6. Utility 선택: 선행조건을 통과한 행동을 점수 매겨, `min_action_score` 이상인 최고점을 시작한다. 최고점이 진행 중인 행동이면 유지한다. 후보가 없으면 대체 행동(`fallback_action_id`), 그것도 안 되면 Idle.
7. 욕구의 다음 범주 경계 시각을 `need_boundary` 타이머 인터럽트로 예약한다(경계를 1ms 지난 시각. 경계가 지금 막 지나는 중이면 예약하지 않는다).

결정마다 결정 기록 하나를 남긴다.

**합산식(범위 고정)**

```
score = base
      + need_weight          × need           (그 행동이 답하는 욕구의 긴급도 = 값 / need_max)
      + personality_weight   × personality    (성격 축의 가중 평균. 음수 가중치는 1 - 축 값)
      + environment_weight   × environment    (달력 하루의 시간대 안이면 1, 밖이면 0)
      + relationship_weight  × relationship   (Phase 4는 값 0)
      + memory_weight        × memory         (Phase 4는 값 0)
      + current_action_bonus × commitment     (진행 중인 행동이면 1)
      + score_jitter         × jitter         (NPC RNG의 0..1)
```

- 항 값 여덟 개와 가중치는 쓰기 직전에 전부 [0, 1]로 자른다(유한하지 않으면 0). 그래서 데이터가 무엇이든 `0 ≤ score ≤ 6 + current_action_bonus + score_jitter`다. 나누어 정규화하지는 않는다(행동끼리 비교하려면 같은 척도의 합이어야 한다).
- docs/05 §9.2의 `goal_alignment`와 비용 항(`risk_cost`·`travel_cost`·`resource_cost`)은 Phase 4 식에 없다(목표 모델이 없고, 이동 거리·자원은 실행기만 안다). 자원 없음·경로 없음은 실행기의 실패 사유와 재시도 쿨다운으로 돌아온다.
- 순서: 점수 큰 것 → `fixed_priority` 큰 것 → `action_id` 작은 것.
- 난수는 `npc.rng`만 쓴다. 평가 한 번에 **카탈로그의 행동마다 한 개**(ID 순, 후보든 아니든)를 뽑는다. 선행조건에 따라 뽑는 개수가 달라지지 않게 한 것이다. `score_jitter`가 0이면 뽑지 않는다.

**선행조건과 탈락 사유(`rejected`의 `code`)**: `not_selectable`, `cooldown`(실패 뒤 재시도 쿨다운), `no_job`(`requires_job`인데 정의에 업무 역할·작업 건물이 없음), `need_too_low`(긴급도가 `min_need_urgency` 미만), `need_in_danger`(`blocked_by_danger_need`인데 욕구 하나라도 위험 범주: D3의 업무 거부).

**출하 행동 여섯(`resources/definitions/npc_actions/`)**

| ID | 라벨(수행/이동) | 고정 우선순위 | base | 욕구 항 | 성격 항 | 환경 항 | 선행조건 | 최소 지속 |
|---|---|---|---|---|---|---|---|---|
| `drink` | eat / walk | 60 | 0 | thirst × 1.0 | - | - | 긴급도 ≥ 0.25 | 5초 |
| `eat` | eat / walk | 50 | 0 | hunger × 1.0 | - | - | 긴급도 ≥ 0.25 | 5초 |
| `rest` | sleep / walk | 40 | 0 | fatigue × 1.0 | - | 22~6시 × 0.3 | 긴급도 ≥ 0.3 | 30초 |
| (F-6에서 바뀜) | | | | | | | `rest`는 낮잠(긴급도 ≥ 0.7, 시간대 없음)이 되고 밤잠 `sleep`이 생겼다: §17.11 | |
| `work` | work / walk | 30 | 0.2 | - | conscientiousness × 0.1 | 8~18시 × 0.2 | 직업 있음, 위험 범주 욕구 없음 | 20초 |
| `wander` | idle / walk | 10 | 0.1 | - | openness × 0.05 | - | - | 3초 |
| `flee` | flee / flee | 100 | 1.0 | - | - | - | 후보 아님(하드 인터럽트만) | 0초, 재시도 2초 |

**상태 머신(`NpcDecisionState`)**: 결정 사이에 NPC가 머무는 상태는 `idle`·`navigate`·`perform`·`recover` 넷이고(저장되는 것도 이 넷), `evaluate`·`plan`·`interrupt`는 결정 한 번 안에서 지나간다(결정 기록의 `path`에 남는다).

| 에서 | 로 |
|---|---|
| `idle` | `evaluate`, `interrupt`(하드 인터럽트) |
| `evaluate` | `idle`(할 것 없음), `plan`(새 행동), `navigate`·`perform`(진행 중인 행동 유지), `interrupt`(더 나은 행동으로 교체) |
| `plan` | `navigate`(실행기가 받음), `recover`(실행기가 거절) |
| `navigate` | `perform`(도착), `evaluate`(재평가), `interrupt`, `idle`(완료) |
| `perform` | `evaluate`, `interrupt`, `idle`(완료) |
| `interrupt` | `plan`(다음 행동), `recover`(실패), `idle`(할 것 없음) |
| `recover` | `evaluate`(쿨다운 끝), `interrupt`(하드 인터럽트) |

표에 없는 전이는 거부하고 센다(`illegal_transition_count`, 테스트는 0을 기대).

**실패와 Recover**: 실패(실행기가 시작을 거절, 또는 진행 중 실패 보고)는 ① 그 행동에 재시도 쿨다운을 건다: 행동의 `retry_cooldown_sec`(없으면 설정값) × 2^(연속 실패 - 1), 최대 `retry_cooldown_max_sec`. ② NPC를 `recover`에 `recover_cooldown_sec` 동안 둔다(끝나는 시각을 `recover_done` 타이머로 예약). 그동안은 하드 인터럽트만 통한다. 실패 사유 코드는 snake_case ID이고(실행기가 정한 것 그대로, ID가 아니거나 48자를 넘으면 `bad_failure_code`), `last_failure`와 결정 기록에 남는다. 완료(`action_done`)는 그 행동의 연속 실패 횟수를 지운다.

**하드 인터럽트 "보이는 좀비로부터 도주"(D3)**: NPC는 `threat_sight_range_m` 안의 살아 있는 좀비를, 사이를 구조물이 막지 않으면 본다. 판정은 좀비 시야와 같은 훅 `ServerWorld.is_line_blocked(npc 위치, 좀비 위치)`다. 시야각은 없다(어느 방향이든 알아챈다). 좀비 시스템은 읽기만 한다(좀비 코드 변경 없음, 좀비는 NPC를 모른다). 가장 가까운 것(같으면 ID 작은 것)이 위협이다.

- 결정할 때마다 결정 함수가 직접 본다(3단계).
- 결정 사이에는 `NpcThreatSensor` 단계가 `threat_check_period_sec`마다(10칸으로 나눠) 깨어 있는 NPC를 살피고, 보이는 좀비가 있고 도주를 시작할 수 있으면 `request_interrupt(npc_id, "threat_seen")`을 부른다. 그래서 원거리 단계(주기 10초)의 NPC도 주기를 기다리지 않는다. 센서는 아무것도 정하지 않고 상태도 없다(칸은 스케줄러의 저장된 시계에서 나온다). 실행기가 없거나 좀비가 없으면 비교 몇 번으로 끝난다.
- 도주의 목표는 `{threat_id, threat_position: [x, y, z]}`다. 얼마나 멀리·어디로 가는지와 끝나는 조건은 실행기 몫이다. 도주가 끝났는데(`action_done`) 아직 보이면 새 목표로 다시 도주한다.

**결정 기록(`NpcDecisionComponent.records()` 링, 신호 `decided`)**: JSON-safe Dictionary. P4-8 오버레이와 테스트의 근거다. NPC당 `record_capacity`개(오래된 것부터 버림), 저장하지 않는다(재시작 뒤에는 다음 결정부터 다시 쌓인다).

| 키 | 값 |
|---|---|
| `sequence` | 그 NPC의 결정 순번(저장되는 `decision_count`) |
| `at_usec`, `world_time` | 스케줄러 시계(정수 µs), 달력 시각 |
| `reasons` | 스케줄러가 준 사유 목록 |
| `state_before`·`action_before`, `state_after`·`action_after` | 결정 전후의 상태와 행동 |
| `path` | 지나간 상태(첫 값 = `state_before`) |
| `hard_interrupt` | `""` 또는 `"threat_visible"` |
| `candidates` | 상위 `record_top_candidates`개, 좋은 순: `{action_id, score, fixed_priority, values: {항: 0..1}, terms: {항: 가중치 × 값}}`. 항 이름은 `base`·`need`·`personality`·`environment`·`relationship`·`memory`·`commitment`·`jitter`. 후보를 보지 않은 결정(최소 지속, Recover, 하드 인터럽트)은 빈 목록 |
| `rejected` | `[{action_id, code}]`: 선행조건에서 떨어진 행동 |
| `chosen`, `fallback` | 시작했거나 유지한 행동(없으면 `""`), 대체 행동이었는지 |
| `outcome` | `started`·`switched`·`kept`·`min_duration`·`recovering`·`nothing`·`failed`·`until_done` |
| `completed` | 이 결정에서 완료 보고를 받은 행동 |
| `failure` | `{}` 또는 `{action_id, code}` |
| `target` | 실행기에 준 목표 |

`runs_until_done`(P4-Z, `NpcActionDefinition`, 기본 꺼짐, 쉬기(낮잠)와 F-6의 밤잠 `sleep`만 켬. 밤잠·낮잠 규칙은 §17.11): 켜진 행동이 진행 중이면 Utility 선택이 바꾸거나 멈추지 않고 결정 기록 `outcome` 이 `until_done` 이다. 끝나는 것은 실행기의 완료·실패 보고, 하드 인터럽트(도주), 다른 욕구가 위험 범주에 든 때뿐이다(docs/15 P4-172).

**저장(`decision` 구성 요소 문서, schema 1)**: `{state, action_id, action_started_at_usec, target, cooldowns: {action_id: 끝 시각}, failures: {action_id: 연속 횟수}, last_failure: {} | {action_id, code, at_usec}, recover_until_usec, decision_count}`. 시각은 전부 스케줄러 시계의 정수 µs(-1 = 없음)다. `restore_document`가 모양과 일관성(행동·시작 시각은 `navigate`·`perform`에만, `recover_until_usec`은 `recover`에만)을 검증한다. `recover_done`·`need_boundary`·`threat_seen` 인터럽트는 `schedule` 구성 요소(§17.3)에 저장된다.

**실행기 계약(`NpcActionExecutor`, P4-5a·P4-5b가 구현)**

```gdscript
func begin(world: ServerWorld, npcs: NpcService, npc: NpcState, action: NpcActionDefinition, target: Dictionary) -> String
func is_running(npc_id: String) -> bool
func cancel(world: ServerWorld, npcs: NpcService, npc: NpcState) -> void
```

- `begin`: 그 NPC의 행동을 시작한다. `""` = 받았다(이제 실행 중), 그 밖 = 실패 사유 코드(아무것도 실행·예약·보고하지 않는다). `target`이 `{}`이면 실행기가 행동 ID와 NPC(정의의 집·작업 지점, 맵의 NPC 지점)에서 장소를 찾는다.
- 보고는 스케줄러 인터럽트로 한다(인터럽트는 `schedule`에 저장되므로 저장을 넘겨도 사라지지 않는다):
  - `scheduler.request_interrupt(npc_id, "action_arrived")`: 장소에 도착해 수행을 시작했다(행동당 한 번. 갈 길이 없는 행동은 바로 보고, 도착이 곧 끝인 행동(배회)은 생략하고 `action_done`만 보고해도 된다).
  - `scheduler.request_interrupt(npc_id, "action_done")`: 끝났다.
  - `scheduler.request_interrupt(npc_id, NpcActionExecutor.failed_reason(code))` = `"action_failed_<code>"`: 더 할 수 없다. 공용 코드: `unsupported_action`, `no_path`, `target_gone`, `reserved`, `no_resource`(그 밖의 snake_case ID도 된다. 48자 이하).
- 한 NPC에 행동 하나. 다른 행동이 실행 중일 때 `begin`은 오지 않는다(결정 함수가 먼저 `cancel`한다).
- 완료·실패 보고 뒤와 `cancel` 뒤에는 실행기에서도 그 행동이 끝난 것이다: `is_running`은 false, 예약은 풀리고, 더는 보고하지 않는다. `cancel`은 보고하지 않는다.
- 저장: 실행기는 진행 중 행동·남은 경로를 자기 `NpcComponent`에 저장해, 복구 뒤 `is_running`이 저장 전과 같게 답해야 한다(D11). 결정 함수는 고른 행동 ID와 준 목표만 저장한다.
- 욕구의 활동 전환(`NpcNeeds.set_activity`: 쉬기 = `resting`, 일하기 = `working`)과 욕구 감소(`satisfy`)는 실행기(P4-5b)가 수행 시작·종료 때 한다. 결정 함수는 욕구를 읽기만 한다.
- 난수는 `npc.rng`만.

**행동 라벨(P4-7 연결)**: `NpcDecisionComponent.label_of(npc: NpcState) -> String`이 `(NpcState) -> String` 순수 함수다. `navigate`면 행동의 `navigate_label`, `perform`이면 `observable_label`, 그 밖은 `idle`. `ServerComposition.install_net_modules`가 `NpcNetModule.new(config.npc_net, NpcDecisionComponent.label_of)`로 넘긴다(§17.5의 주입 자리). 마시기는 전선 라벨에 없어 `eat`으로 보인다.

**조립**: `CompositionConfig.npc_decision`(설정)·`npc_actions`(카탈로그)가 생겼다. `ServerComposition.create_world`는 `config.npc_decider`가 null이면 `NpcUtilityDecider.new(config.npc_decision, config.npc_actions, config.npc_needs)`를 만들어 `NpcScheduler.install`에 넘기고, `decider.install(npcs, scheduler)`로 `decision` 구성 요소와 `threat_sensor` 단계(스케줄러 뒤)를 등록한다. 테스트가 자기 결정 함수(`config.npc_decider`)를 주면 그것이 쓰이고, 그것이 `NpcUtilityDecider`일 때만 구성 요소·센서가 등록된다. **P4-5a는 이 자리에서 `(npc_decider as NpcUtilityDecider).set_executor(실행기)` 한 줄을 더한다.**

**결정론(D11)**: 후보는 ID 순으로 보고, 평가당 난수 개수가 일정하고, 최소 지속·쿨다운·Recover는 정수 시계로 센다. 같은 시드의 두 실행은 결정 기록이 글자까지 같다. 저장 → 복구한 실행은 끊지 않은 실행과 같은 결정을 같은 틱에 내린다(테스트). 단, 저장은 float(달력 시각·욕구 값)를 14자리로 반올림하므로 복구한 실행의 점수는 끝자리가 다르다. 욕구가 문턱을 넘는 바로 그 순간에 결정이 걸려도 끝자리에 따라 갈리지 않도록 여유값을 뒀다(경계 타이머 +1ms, 지금 지나는 경계는 예약 안 함, 문턱 판정 여유, 시간대 판정 여유). 점수가 끝자리까지 같은 두 후보(`score_jitter`가 0이 아니면 사실상 없다)는 이 보장 밖이다(docs/15 P4-166).

**테스트(`tests/unit/npc_decision_test.gd`, 19개)**: 출하 데이터 검증과 잘못된 데이터 거부, 전이 표 전체, 항 자르기와 합산식, 구성 요소 저장·잘못된 문서 거부, 실행기 없는 기본 조립은 아무것도 정하지 않음, 배고픈 NPC의 먹기 선택과 기록·라벨, 동점 해소 순서, 흔들림은 NPC RNG만, 유지 보너스(보너스 0이면 뒤집히는 것과 대조)와 20초 진동 없음, 최소 지속 시간, 대체 행동과 Idle, 선행조건, 실패 → Recover → 쿨다운 두 배 → 성공 시 초기화 → `executor_lost` → 잘못된 코드, 욕구 경계 타이머, 좀비를 보면 업무 중단·도주하고 벽 뒤 좀비는 못 봄, 시야 밖 좀비와 도주 실패, 같은 실행 두 번의 기록 일치, 다섯 시점의 저장 → 복구 뒤 결정 일치와 끝 상태·RNG 일치, 25명 측정. 실행기는 요청만 적는 스텁이다.

### 17.7 NPC 행동 실행 계층(P4-5a, 단계 `executor`, 구성 요소 `executor`)

결정된 행동을 **어떻게** 수행하는지만 맡는다: 이동(경로·걸음), 닫힌 문, 지점 예약, 실패 사유. **무엇을** 할지는 결정 계층(P4-4)이, 그 자리에서 하는 일(먹기·마시기·쉬기·일하기)은 P4-5b가 맡는다. 프로토콜·`PROTOCOL_VERSION`은 바꾸지 않았다(위치는 P4-7이 `set_npc_transform` 결과를 그대로 보낸다). `NpcState`·`NpcService`·스케줄러(P4-1·P4-3)는 고치지 않았다. 수치와 규칙은 전부 PROVISIONAL(docs/15 §17.7, docs/13 §16.4)이다.

**파일(`scripts/domain/npc/behaviours/`, 노드 없음)**

| 구성 요소 | 계약 |
|---|---|
| `NpcExecutorSettings` (`data/tuning/npc_executor_settings.tres`) | `walk_speed_mps`(1.4), `run_speed_mps`(3.6), `max_planning_nodes_per_tick`(24), `max_search_nodes_per_tick`(8), `max_plans_per_tick`(4), `max_search_nodes`(2048), `min_replan_interval_sec`(1.0), `max_replans_per_action`(3), `door_pause_sec`(0.3). 전부 행동 시간(D10). `validate()` |
| `NpcSpotDefinition`·`NpcSpotSet` (`resources/definitions/npc_spots/dev_test_map_spots.tres`) | D7의 NPC 지점 데이터. 아래 "지점 데이터" |
| `NpcReservations` | "지점 → NPC", "NPC → 지점" 표(한 지점 한 NPC, 한 NPC 한 지점). 규칙은 없고 실행기만 쓴다. 저장하지 않는다(저장되는 것은 NPC 쪽 `reserved_spot_id`) |
| `NpcExecutorState` (`executor`) | NPC 한 명이 하던 일. 아래 "저장" |
| `NpcExecutor` (`NpcStage`, `executor`) | 아래 |

**조립**: `ServerComposition`에서 `NpcScheduler.install` **바로 뒤**에 `NpcExecutor.install(npcs, config.npc_executor, npc_scheduler, config.structures, StructureGrid, config.npc_spots, config.map_content)`. 스케줄러 단계 뒤라서, 결정이 시작한 행동은 같은 틱에 계획·출발한다. `CompositionConfig`에 필드 둘: `npc_executor`(`from_defaults()`가 읽고 `validate()`가 검사), `npc_spots`(`from_defaults()`가 기본 지점 파일을 읽는다. 건물을 가리키는 지점은 그 맵 콘텐츠(`map_id` 일치)가 있을 때만 쓰이고, 맵 콘텐츠가 없는 테스트 조립에서는 자리가 없는 지점이 된다). 결정 함수에 `on_executor_attached(executor)` 메서드가 있으면 조립이 실행기를 넘겨 준다(`NpcExecutor.DECIDER_HOOK`. `NpcDecider`를 고치지 않으려고 메서드 이름으로 찾는다). 그래서 **기본 조립의 모든 NPC는 `executor` 구성 요소를 갖고**, 아무도 행동을 시작하지 않으면 그 문서는 바뀌지 않으며 단계도 아무것도 저장하지 않는다.

**실행기 API(`NpcExecutor`)**. 행동은 NPC당 하나다. `begin_*`은 `ActionResult`를 돌려주고, 거부(`reason`)는 **그 자리의 대답**이다(아무것도 시작하지 않고 인터럽트도 없다).

| 함수 | 뜻 |
|---|---|
| `begin_move(npc_id, target, run = false, target_entity_id = "")` | 위치까지 걷는다(`run`이면 달린다). `target_entity_id`를 주면 그 엔티티가 월드 등록부에서 사라질 때 `target_gone`으로 실패한다. 거부: `unknown_npc`, `npc_not_awake`, `npc_busy`, `bad_target`(유한하지 않음·플레이 영역 밖·이미 없는 대상) |
| `begin_use_spot(npc_id, spot_id, duration_sec, run = false)` | 지점까지 걸어가 `duration_sec`(행동 시간) 동안 머문다. `NpcExecutor.HOLD`(-1)는 취소할 때까지. 독점 지점은 시작하는 순간 예약된다. 거부: 위 셋 + `unknown_spot`, `bad_duration`, `spot_reserved`(다른 NPC가 쥐고 있음) |
| `cancel(npc_id) -> bool` | 깨어 있는 NPC의 행동을 그 자리에서 끝낸다(연 문은 닫고, 행동이 잡은 예약은 푼다). 아무에게도 알리지 않는다 |
| `is_busy(npc_id)`, `phase_of(npc_id)`, `action_info(npc_id)`, `last_outcome(npc_id)` | 조회. 단계 `idle`·`planning`·`moving`·`using`. `action_info`는 남은 waypoint(`Array[Vector3]`, P4-8 경로선용)를 포함한다. `last_outcome` = `{result: ""/"done"/"failed"/"cancelled", code}`(저장됨) |
| `reserve(npc_id, spot_id)`, `release(npc_id)` | 손으로 하는 예약. `release`까지 유지된다(행동이 끝나도). 다른 지점을 예약하면 앞의 것은 풀린다 |
| `holder_of(spot_id)`, `reserved_spot_of(npc_id)`, `is_spot_free(spot_id, for_npc_id = "")`, `free_spot_ids(kind = "", building_id = "")` | 예약 조회(P4-4의 선행조건·후보 고르기용). `free_spot_ids`는 ID순 |
| `has_spot`, `spot_position`, `spot_definition` | 지점 조회 |
| `queued_npc_ids()`, `diagnostics()`와 공개 진단 변수 | 계획 대기열(다음 차례가 앞), 틱의 계획 노드·차례 수, 걸음 수, 검색·재계획·문 여닫기 누계 |

**결정 계층에 알리는 것**(`NpcScheduler.request_interrupt(npc_id, reason)`: 다음 틱의 결정에 사유로 들어온다). 스케줄러의 사유 이름은 snake_case만 받는다(`:`를 쓸 수 없다). 그래서 실패 코드는 **밑줄로** 붙인다: 조정자 지시의 `"action_failed:<code>"`는 `"action_failed_<code>"`가 됐다(`NpcExecutor.failure_code_of(reason)`이 코드를 떼어 준다).

| 사유 | 때 |
|---|---|
| `action_arrived` | `begin_use_spot`의 NPC가 지점에 도착해 머물기 시작했다(P4-4의 Navigate → Perform) |
| `action_done` | 행동이 끝났다(이동은 도착, 지점 사용은 시간이 다 됨) |
| `action_failed_path_not_found` | 검색 한도(검색당 2048노드·반경 60m) 안에 길이 없다 |
| `action_failed_path_blocked` | 걷다가 막힌 횟수가 `max_replans_per_action`을 넘었다 |
| `action_failed_target_gone` | 대상 엔티티가 사라졌다, 또는 (복구 뒤) 지점이 데이터에 없다 |
| `action_failed_spot_reserved` | 자는 동안 다른 NPC가 그 지점을 가져갔다 |
| `reservation_lost` | 손으로 예약해 둔 지점을 자는 동안 빼앗겼다(실패한 행동은 없다) |

취소는 알리지 않는다. 인터럽트가 거부되면(그 NPC가 이미 16개를 기다림) `dropped_interrupt_count`와 경고 로그가 남고, 결과는 `last_outcome`으로 읽을 수 있다.

**걷기(D12)**: NPC는 점이고 서로 통과한다. 걷는 NPC는 틱마다 다음 waypoint 쪽으로 **한 걸음**(속도 × 행동 delta, waypoint를 넘지 않는다)을 `ServerWorld.resolve_movement("npc", from, to)` **한 번**으로 확인하고 `NpcService.set_npc_transform`으로 옮긴다. 방향(yaw)은 좀비와 같은 규칙이다. waypoint는 검색이 준 타일 중심들이고 마지막은 정확한 목표다. 걸음이 원한 곳에서 끝나지 않으면(새 벽, 메모리에 없는 셀) 서서 `min_replan_interval_sec`을 기다린 뒤 다시 검색하고, 한 행동에서 `max_replans_per_action`번을 넘으면 `path_blocked`다. 다음 타일로 넘어가는 변이 벽이면 부딪히기 전에 같은 처리를 한다. 시뮬레이션되지 않는 셀로 걸어 들어간 NPC는 거기서 언다(P4-1 규칙).

**닫힌 문(D8)**: `GridPathSearch`에 옵션 "문은 지나갈 수 있음"을 더했다(**기본 꺼짐**: 생성자의 마지막 선택 인자 `is_door_edge`, 또는 첫 조각 전의 `set_door_query(callable)`. `GridPathFinder.begin_search`도 같은 선택 인자를 받는다). 켠 검색은 문 질의가 "문"이라고 답한 변을 **직선으로만**(타일 중심 → 옆 타일 중심) 지나갈 수 있는 변으로 보고, 그 변의 모서리를 대각선으로 스치지 않는다. 문이 지금 열려 있든 닫혀 있든 같게 취급하므로 NPC의 경로는 문 상태에 좌우되지 않는다. 옵션이 없는 검색(좀비, `NavigationService.find_path`)은 문 질의를 한 번도 부르지 않고 결과가 전과 같다. 실행기는 `NavigationService.begin_search`로 검색을 만들고 `set_door_query`로 "서 있는 문"을 답한다. 걷다가 자기 타일과 다음 waypoint 타일 사이의 변이 닫힌 문이면 서버 규칙 `BuildingService.set_door_open(world, id, true)`로 열고(`structure_changed` 이벤트가 플레이어가 연 것과 똑같이 공개된다), `door_pause_sec` 동안 서 있다가 지나가고, **문 너머 첫 waypoint에 닿으면 닫는다**. 행동이 끝나거나(완료·실패·취소) 다시 계획할 때도 닫는다. 자기가 연 문만 닫는다(누가 열어 둔 문은 그대로 둔다). 닫으려는데 누가 문에 서 있으면(`blocked_by_entity`) 열어 둔 채 포기하고 `doors_left_open_count`에 센다.

**계획 예산(docs/13 §16.4)**: 검색은 NPC 전용 FIFO에서 기다린다. 틱마다 틱 시작에 기다리던 것 중 앞의 `max_plans_per_tick`(4)개가 차례를 받고, 한 차례는 `max_search_nodes_per_tick`(8)노드까지, 틱 전체는 `max_planning_nodes_per_tick`(24)노드까지다. 끝나지 않은 검색은 맨 뒤로 간다(같은 틱에 두 번 차례를 받지 않는다). 검색당 누적 한도는 `max_search_nodes`와 `NavigationSettings.max_expanded_nodes` 중 작은 값, 반경은 `NavigationSettings.max_search_radius_m`(좀비 설정을 같이 쓴다). 새 행동의 첫 검색은 바로 줄을 서고, `min_replan_interval_sec`은 **한 행동 안의 재검색**에만 걸린다. 좀비의 계획 예산(틱 48노드)과는 따로 센다.

**지점 데이터(D7)**: `NpcSpotSet`(`spot_set_id`, `map_id`, `spots`)의 `NpcSpotDefinition` = `spot_id`(snake_case, 저장에 들어가므로 바꾸지 않는다), `kind`(`bed`·`work`·`water`·`food`), `building_id` + `tile_offset`(맵 건물 안 타일. `building_id`가 비면 월드 타일: 야외 지점·테스트용), `exclusive`(기본 true. false면 여럿이 쓰고 예약하지 않는다). NPC는 그 타일 중심에 선다. 월드에 놓이는 것은 없다(이름 붙은 타일일 뿐이다). `food`는 그 건물의 **보관함이 놓인 타일**이어야 하고(보관함 ID는 월드마다 달라서 데이터에 적을 수 없다: P4-5b가 그 타일의 보관함을 찾는다), 나머지 종류는 보관함 타일이면 안 된다. `validate()`(이름·종류·중복·같은 타일의 독점 지점 둘), `validate_against(map_content, grid, half_extent)`(건물 존재·타일이 건물 안·food 규칙·야외 지점이 플레이 영역 안). 개발 맵 파일은 16곳이다: 침대 5(개발 NPC 다섯의 집 타일), 급수 3(집마다 하나), 식량 보관함 3(집마다 하나), 작업 지점 5(개발 NPC 다섯의 작업 타일). 소유권·배급 규칙은 없다(D7).

**예약 규칙**: 독점 지점은 한 NPC만, NPC 한 명은 한 지점만 쥔다. `begin_use_spot`이 잡은 예약은 그 행동이 끝날 때(완료·실패·취소) 풀린다. 손으로 한 예약(`reserve`)은 `release`까지 남는다(그 지점을 쓰는 행동이 끝나도). **깨어 있는 NPC만 지점을 쥔다**: 잠든(셀이 시뮬레이션되지 않는) NPC의 지점은 그동안 비어 있고, 깨어날 때 되찾는다. 그 사이 남이 가져갔으면 되찾지 못하고 `action_failed_spot_reserved`(그 지점을 쓰던 행동) 또는 `reservation_lost`를 듣는다. 같은 틱에 깨어난 둘이 같은 지점을 원하면 ID가 작은 쪽이 갖는다. 제거된 NPC는 아무것도 쥐지 않는다.

**저장(D11)**: NPC가 하던 일은 전부 구성 요소 문서에 있다.

```text
components.executor = {schema_version: 1,
  phase: "idle"/"planning"/"moving"/"using", kind: ""/"move"/"use_spot",
  target: [x, y, z], run, spot_id, target_entity_id,
  waypoints: [[x, y, z], ...],       남은 것만, 다음 것이 앞
  timer_usec,                        using: 남은 시간(-1 = 취소까지) / moving: 문 앞 대기 / planning: 재검색 대기
  use_usec, plan_seq, plan_expanded, replans,
  opened_doors: [structure_id],      열었고 아직 닫아야 하는 문
  reserved_spot_id, reservation_auto, last_result, last_code}
systems.npc.stages.executor = {schema_version: 1, next_plan_seq}
```

시간은 전부 정수 마이크로초의 남은 양(틱마다 행동 delta를 반올림해 뺀다), 위치는 32비트 float 셋이라 저장을 거쳐도 값이 그대로다. 그래서 걷던 NPC는 복구 뒤 **다시 계획하지 않고** 같은 waypoint를 같은 틱에 밟는다. 진행 중이던 **검색**은 저장하지 않는다(D11). 대신 대기열 순번(`plan_seq`)과 그때까지 확장한 노드 수(`plan_expanded`)를 저장하고, 복구 뒤 그 NPC의 차례가 오면 같은 입력으로 검색을 그 노드 수만큼 한 번에 다시 돌린 뒤 이어 간다(같은 입력의 검색은 조각 크기와 무관하게 같은 상태가 된다). 그래서 검색 중에 저장한 실행도 끊지 않은 실행과 **같은 틱에** 검색이 끝난다(D11이 허용한 "새로 검색"보다 강하다). NPC는 항상 ID 순서로 처리하고, 깨어난 NPC의 예약·대기열 복귀도 ID 순서로 한꺼번에 정리한다(메모리에 올라온 순서에 기대지 않는다). 잠든 NPC의 행동은 그대로 얼어 있다가(타이머도 멈춘다) 깨어나면 이어 가고, 검색 중이었다면 처음부터 다시 검색한다(대기열 자리는 유지). 단계 문서는 대기열 순번 하나뿐이고, 한 번도 계획하지 않은 월드는 저장하지 않는다. `restore_document`는 모양·범위·이름을 검증하고 틀리면 그 NPC를 올리지 않는다(P4-1 규칙). 복구했는데 지점이 데이터에서 사라졌으면 그 행동은 `target_gone`으로 끝난다.

**비용**: 행동 중인 NPC가 없는 틱은 아무것도 보지 않는다. 걷는 NPC 한 명은 틱당 `resolve_movement` 한 번과 변 조회 한 번이다. 실제 시간은 재지 않았다(P4-Z, docs/15 §17.7).

**P4-4·P4-5b가 쓰는 법**: 결정 함수는 `on_executor_attached`로 실행기를 받아 약한 참조로 쥔다. 후보의 선행조건은 `is_spot_free`/`free_spot_ids`, 실행은 `begin_*`의 반환값(거부면 다른 후보), 진행은 인터럽트 사유(`action_arrived` → Perform, `action_done` → Evaluate, `action_failed_*` → Recover)와 `last_outcome`으로 본다. 하드 인터럽트(도주)는 `cancel` 뒤 `begin_move(..., true)`. P4-5b의 쉬기는 `begin_use_spot(침대, HOLD)` 뒤 `action_arrived`에서 회복을 시작하고 끝낼 때 `cancel`, 먹기는 `begin_use_spot(food 지점, 먹는 시간)` 뒤 `action_done`에서 그 타일의 보관함과 거래한다. P4-7의 행동 라벨(걷기 등)은 `phase_of`·`action_info`로 만들 수 있다.

**테스트**: `tests/unit/npc_executor_test.gd`(설정·지점 데이터, 벽 돌아 걷기와 걸음당 `resolve_movement` 한 번, 문 열고 지나가 닫기와 좀비 기본 검색에는 여전히 막힘, FIFO와 노드 예산, 예약의 독점과 완료·실패·취소·잠듦·제거 때 해제, 같은 틱에 깨어난 둘의 지점 다툼, 실패 사유와 인터럽트, 저장 → 재시작 → 복구가 끊지 않은 실행과 틱 단위로 같은 것(걷는 중·문 앞·문간·검색 중·지점 사용 중·잠든 채·메모리 밖에서 저장), 붐비는 계획 대기열의 저장 복구, 같은 대본 두 번 실행이 같은 것, 잘못된 문서 거부), `tests/unit/npc_executor_search_test.gd`(검색 옵션: 꺼져 있으면 결과가 전과 같고 문 질의를 부르지 않음, 켜면 닫힌 문을 직선으로 통과, 모서리 대각선 금지, 문 상태와 무관).

### 17.8 NPC 기본 행동과 결정·실행 연결(P4-5b, 단계 `behaviours`, 구성 요소 `behaviour`)

> F-28(§17.13): 생성 건물에 혼자 사는 NPC는 그 건물에서 계산한 자리만 쓰고 일터가 없어 `work`를 고르지 않는다. 아래의 집·일터·음식 자리 설명은 개발 맵의 집에 사는 NPC(생성 맵이 없는 월드)의 것이다.

결정 계층(P4-4, §17.6)이 고른 행동을 **실제로 하는 것**이다: 먹기·마시기·쉬기·일하기·배회·도주. 이동과 지점 예약은 실행기(P4-5a, §17.7)가 하고, 이 계층은 "어디로 갈지"와 "거기서 무슨 일이 일어나는지"를 맡는다. 이 티켓부터 **기본 조립의 NPC가 스스로 결정하고 움직인다**. 프로토콜·`PROTOCOL_VERSION`은 바꾸지 않았다. `needs/`·`scheduling/`·`mind/`·`decision/`의 코드는 고치지 않았다. 수치와 규칙은 전부 PROVISIONAL(docs/15 §17.8)이다.

**파일(`scripts/domain/npc/behaviours/`, 노드 없음)**

| 구성 요소 | 계약 |
|---|---|
| `NpcBehaviourSettings` (`data/tuning/npc_behaviour_settings.tres`) | `inventory_slots`(4), `eat_duration_sec`(6), `drink_duration_sec`(4), `drink_thirst_reduction`(60), `rest_until_fatigue`(5), `rest_check_period_sec`(2), `work_shift_sec`(120), `wander_radius_m`(8), `wander_linger_sec`(5), `flee_distance_m`(12). 시간은 행동 시간(D10). `validate()` |
| `NpcBehaviourState` (`behaviour`) | NPC 한 명의 행동 진행·소지품·한 일. 아래 "저장" |
| `NpcBehaviours` (`NpcStage`, `behaviours`) | 행동 여섯의 규칙. 아래 |
| `NpcBehaviourExecutor` (`NpcActionExecutor`) | P4-4의 실행기 계약(`begin`·`is_running`·`cancel`)을 `NpcBehaviours`로 넘기는 이음매. 결정 함수가 쥐고, 단계는 약한 참조로만 본다 |
| `NpcSpotDefinition`의 새 필드 `stock_item_id`·`stock_units` | food 지점의 보관함에 월드마다 한 번 넣는 초기 식량(아래 "식량") |

**연결(조립)**: `ServerComposition`에서 `NpcExecutor.install` 뒤에 `NpcBehaviours.install(npcs, config.npc_behaviour, npc_executor, config.catalog, StructureGrid, config.npc_spots, config.map_content)`, 이어서 결정 함수가 `NpcUtilityDecider`이고 아직 실행기가 없으면 `set_executor(npc_behaviours.action_executor())`. 단계 순서는 scheduler → threat_sensor → executor → behaviours다. `CompositionConfig.npc_behaviour`(`from_defaults()`가 읽고 `validate()`가 검사)가 **null이면 행동 계층을 넣지 않는다**: 결정 함수에 실행기가 없어 NPC는 아무것도 정하지 않고 서 있다(NPC의 행동이 아닌 것을 보는 테스트가 쓰는 스위치). 실행기를 직접 들고 만든 결정 함수(테스트의 가짜 실행기)는 그대로 둔다. 테스트용 결정 함수에 `on_behaviours_attached(behaviours)` 메서드가 있으면 단계를 넘겨 준다(`on_executor_attached`와 같은 방식).

**실행기와의 접점**: `NpcExecutor`에 `set_listener(callable)`과 `tell_scheduler(npc_id, reason)`을 더했다. 듣는 쪽이 있으면 실행기의 보고(`action_arrived`·`action_done`·`action_failed_<code>`·`reservation_lost`)는 스케줄러가 아니라 듣는 쪽으로 간다. `NpcBehaviours`가 듣고, **자기가 시작한 행동의 NPC**는 아래 규칙대로 처리한 뒤 결정 계층에 알리고, 그 밖의 NPC(누가 실행기를 직접 부른 경우)의 보고는 그대로 스케줄러에 넘긴다.

**행동 여섯**(`NpcActionDefinition.action_id`로 고른다. 다른 ID는 `unsupported_action`으로 거부)

| 행동 | 어디로 | 거기서 | 끝 |
|---|---|---|---|
| `eat` | 음식을 들고 있으면 제자리. 아니면 food 지점(집 건물 것 먼저, 그다음 가까운 것. 비어 있다고 알려진 보관함은 건너뛴다) | 도착하면 그 타일의 보관함에서 음식 **한 단위**를 NPC 인벤토리로 `InventoryService.transfer_item`. `eat_duration_sec` 뒤 그 단위를 없애고(`remove_item`) 아이템 정의의 소비 효과(`consume_hunger_reduction`·`consume_thirst_reduction`)만큼 `NpcNeeds.satisfy` | `action_done`. 음식이 없으면 `no_resource` |
| `drink` | 비어 있는 water 지점(집 건물 먼저) | `drink_duration_sec` 머문다. 물은 무한 | thirst를 `drink_thirst_reduction`만큼 `satisfy`, `action_done` |
| `rest` | 비어 있는 bed 지점(집 타일에 가까운 것). 없으면 **제자리** | 도착하면 `NpcNeeds.set_activity(resting)`: fatigue가 달력 시간으로 내려간다(P4-2) | `rest_check_period_sec`마다 보고 fatigue ≤ `rest_until_fatigue`면 스스로 일어나 `action_done`. 결정 계층이 먼저 취소할 수 있다(도주 인터럽트, 더 급한 행동) |
| `work` | 작업 건물의 work 지점 | `set_activity(working)`(fatigue가 빨리 오른다). 머무는 동안 `worked_usec`를 틱마다 더한다. 생산은 없다(Phase 6) | `work_shift_sec` 뒤 `action_done`(다음 결정이 다시 일을 고를 수 있다) |
| `wander` | 집 타일(없으면 지금 자리)에서 `wander_radius_m` 안의 무작위 위치. NPC 자신의 난수 두 개 | `wander_linger_sec` 서 있는다 | `action_done`(`action_arrived`는 내지 않는다: 계약이 허용) |
| `flee` | 결정 계층이 준 `target.threat_position`의 정반대로 `flee_distance_m`, 달려서 | 없음 | 도착하면 `action_done`(좀비가 아직 보이면 결정 계층이 다시 도주를 시작한다) |

지점을 쓰는 행동은 실행기의 `begin_use_spot`(독점 지점은 걷는 동안부터 예약, 끝나면 해제)이고, 배회·도주는 `begin_move`다. 행동이 끝나면(완료·실패·취소) 욕구 모델의 활동은 `idle`로 돌아간다.

**결정 계층이 듣는 것**(P4-4의 이름 그대로): `action_arrived`(그 자리에서 행동을 시작함: Navigate → Perform), `action_done`, `action_failed_<code>`. 코드는 `no_path`(실행기의 `path_not_found`·`path_blocked`), `target_gone`(그런 지점이 없음, 지점이 사라짐), `reserved`(자는 동안 지점을 빼앗김), `no_resource`(도착해 보니 음식이 없음). `begin`이 바로 돌려주는 거부 코드는 같은 코드와 `not_ready`(NPC가 깨어 있지 않음), `unsupported_action`이다. 취소는 아무것도 알리지 않는다.

**이벤트(시그널)**: `behaviour_started(npc_id, action_id, info)`, `behaviour_finished(npc_id, action_id, info)`(먹기는 `item_definition_id`·`hunger`, 마시기는 `thirst`, 쉬기는 `fatigue`, 일하기는 `worked_usec`), `behaviour_failed(npc_id, action_id, code)`, `behaviour_cancelled(npc_id, action_id)`. 아직 듣는 쪽은 테스트뿐이다(기억·감정 기록은 Phase 5).

**NPC 인벤토리(D2)**: NPC마다 `InventoryService`의 detached inventory 하나(보관함과 같은 종류, `inventory_slots`칸). 구성 요소가 메모리에 올라올 때(`on_attached`) 만들거나 저장된 ID·아이템으로 되살리고, 내려갈 때(`on_detached`) 돌려준다. 완전히 제거되는 NPC의 소지품은 게임에서 사라진다(ID 은퇴). 지금 들 수 있는 것은 먹으려고 꺼낸 음식 한 단위뿐이다: 먹는 도중 취소되면 그대로 들고 있다가 다음 `eat` 때 제자리에서 먹는다. 줍기·거래·절도는 없다.

**식량**: NPC는 보관함을 "수색"하지 않는다(전리품 표를 굴리지 않고, 들어 있는 것만 본다). 개발 맵의 전리품만으로는 며칠을 못 먹으므로 food 지점에 초기 식량(`stock_item_id`·`stock_units`: 개발 맵은 집마다 `dev_food_ration` 40단위(2026-11-23까지 20))을 적고, 그 지점에 NPC가 처음 먹으러 **도착했을 때 한 번** 그 타일의 보관함에 넣는다(월드마다 한 번: 넣은 지점 목록이 단계의 월드 문서). 보충은 없다. 맵 콘텐츠 파일은 바꾸지 않았다.

**저장(D11)**

```text
components.behaviour = {schema_version: 1,
  action_id, step: ""/"going"/"performing", timer_usec(-1 = 자기 타이머 없음), spot_id,
  counts: {eat, drink, rest, work, wander, flee, failed, <action>_cut: 정수},
  worked_usec, inventory_id, items: [ItemInstance.to_dict()]}
systems.npc.stages.behaviours = {schema_version: 1, stocked: [spot_id]}
```

이 구성 요소의 수는 전부 정수(마이크로초·횟수)와 이름이다(아이템 문서는 인벤토리의 형식). `counts`는 완료한 행동, 실패(`failed`), 하던 중에 끊긴 행동(`<action>_cut`)의 횟수다. 걷기·예약은 `executor`, 고른 행동은 `decision` 구성 요소가 저장하므로, 복구 뒤 `is_running`은 저장 전과 같이 답하고 먹던 NPC는 남은 시간만큼 먹고 끝낸다. 저장된 행동이 실행기가 모르는 이동을 가리키면(다른 빌드의 저장) 그 행동은 `target_gone`으로 끝난다.

**P4-7 행동 라벨**: `NpcDecisionComponent.label_of`가 이제 실제로 바뀐다(걷는 중 `walk`, 먹기·마시기 `eat`, 쉬기 `sleep`, 일하기 `work`, 도주 `flee`). `drink` 라벨은 프로토콜 변경이라 만들지 않았다(마시기는 `eat`로 보인다).

**테스트**: `tests/unit/npc_behaviour_test.gd`(행동마다: 어디로 가는지, 보관함·인벤토리·욕구·활동의 변화, 보고와 이벤트, 실패, 구성 요소 문서의 텍스트 왕복과 거부, 재시작·셀 해제 뒤 소지품과 진행), `tests/unit/npc_behaviour_day_test.gd`(전용 서버와 같은 조립·개발 맵·개발 NPC 5명: 달력 하루 동안 지시 없이 먹고 마시고 쉬고 일함, 같은 seed 두 번의 결정·이벤트 일치, 저장 → 재시작 → 복구가 끊지 않은 실행과 일치, 일하던 NPC가 좀비를 보고 도주, 25명 비용 측정).

### 17.9 NPC AI 디버그 오버레이(P4-8, NetModule `NpcDebugNet`)

`NpcDebugQuery`는 서버 메모리에 있는 NPC 하나를 **읽기만** 하는 개발용 조회다. 상태·목표·관찰 행동, 최근 결정 기록의 상위 후보와 항별 점수, 욕구·감정·방향별 관계·최근 기억, 마지막 실패/취소, 실행기의 남은 waypoint와 목적지, LOD, 다음 결정 일정, 스케줄러·실행기 진단, NPC RNG seed/state와 결정 순번을 반환한다. 반환값은 벡터를 숫자 배열로 바꾼 JSON-safe Dictionary이고, 메모리에 없으면 `{schema_version: 1, found: false, npc_id}`다. 조회는 어떤 구성 요소도 갱신하지 않으며 `dump_npc`/`format_dump`는 같은 결과를 한국어 여러 줄 문자열로 만든다.

`ServerComposition`은 이미 설치한 `NpcScheduler`와 `NpcExecutor`의 정확한 인스턴스를 조회에 주입하고 `ServerWorld`의 런타임 메타데이터에 붙인다. 기존 `root`·`needs`·`scheduling`·`decision`·`behaviours`·`mind` 계약은 바꾸지 않았다. `inspect_count`는 꺼진 서버에서 조회가 일어나지 않았음을 검증하는 진단값이며 게임 규칙이나 저장 데이터가 아니다.

**개발 설정과 권한**: `CompositionConfig.npc_debug`는 `data/tuning/npc_debug_settings.tres`를 읽는다. 출하 기본값은 `enabled=false`, `allow_all_player_keys=false`, 허용 키 목록은 비어 있다. 서버가 명시적으로 켠 뒤 `allowed_player_keys`에 접속자의 `player_key`가 있거나 개발 조립에서 `allow_all_player_keys=true`일 때만 구독할 수 있다. 설정이 꺼져 있거나 권한이 없으면 구독을 지우고 상태/거부 사유만 그 peer에게 보내며 `NpcDebugQuery`를 호출하지 않는다. 일반 `NpcNet` 공개 행에는 이 정보가 추가되지 않는다.

**구독과 전송**: 접속자 하나는 NPC ID 하나만 구독한다. `NpcDebugNet`의 네 RPC는 모두 ch0 reliable이다: C→S `_rpc_request_subscribe(npc_id)`, `_rpc_request_unsubscribe()`와 S→C `_rpc_debug_status(payload)`, `_rpc_debug_snapshot(npc_id, found, payload)`. 서버는 기본 2Hz로 돌되, 매 샘플 전에 접속·권한과 그 NPC의 메모리 존재 및 peer의 셀 관심 범위를 확인한다. 메모리/관심 범위 밖이면 조회하지 않고 `found=false`만 보낸다. 다른 peer에게는 보내지 않는다. 구독 해제·접속 종료·권한 상실 때 구독을 지우며 요청은 peer별 기본 4회/초, burst 4로 제한한다. 새 모듈과 RPC 때문에 `BuildInfo.PROTOCOL_VERSION`은 **16 → 17**이다.

**클라이언트 표시**: `ClientView`의 F4는 `NpcDebugPresentation`을 켜고 끈다. 열린 동안 카메라 중심에서 설정 반경 안에 가장 가까운 공개 NPC 이름표 하나(기본 최대 50m)를 고르고 그 ID만 구독한다. 패널은 상태·행동·목표·LOD, 실패/취소 사유, 상위 후보의 합계/항별 점수, 욕구 막대, 남은 waypoint 수와 다음 결정 시간을 한국어로 표시한다. 남은 경로는 NPC의 현재 위치에서 waypoint를 잇는 월드 선이다. 서버가 꺼져 있으면 `서버에서 디버그가 꺼져 있음`, 권한이 없으면 별도 권한 문구, 관심/메모리 밖이면 `NPC 없음`을 표시하고 경로를 지운다. 이 화면은 개발 진단이며 게임 속 정보 공개나 저장 상태가 아니다.

**비용·테스트**: 꺼진 서버, 구독 없음, 조회/서비스 없음이면 서버 물리 틱이 즉시 끝난다. `tests/unit/npc_debug_query_test.gd`는 공개 조회 원천을 한 스냅샷으로 모으고 조회 전후 NPC 저장 상태가 같으며 텍스트 덤프가 여러 줄임을 검사한다. `tests/integration/npc_debug_net_test.gd`는 실제 ENet 서버 1 + 클라이언트 2에서 꺼짐/권한 없음의 조회 0회, 허용된 한 peer만 2Hz 수신, 다른 peer 미수신, 관심 밖의 `found=false`와 조회 0회, 해제·접속 종료 정리를 고정 틱으로 검사한다. 실제 창의 글자 배치와 경로선 미술은 확인하지 않았다.

### 17.11 NPC 밤잠·낮잠(F-6, 행동 `sleep`·`rest`)

FD-11("NPC마다 정해진 시각", 피로 0까지 잠)의 구현이다. 잠 빨리감기(F-5)와 기분대로 일하기(F-19)는 이 절에 없다. 수치는 모두 임시다(docs/15 §17.11, F6-001~F6-010). 전선 형식은 바뀌지 않았다(`PROTOCOL_VERSION` 그대로): 자는 NPC는 전부터 있던 행동 라벨 `sleep`으로 보인다(§17.5).

**데이터**

| 어디 | 값 | 뜻 |
|---|---|---|
| `NpcDefinition.bedtime_hour` | 0 이상 24 미만, 기본 22.0 | 그 NPC가 잠자리에 드는 달력 시각. 이른 값이 아침형, 늦은 값(자정을 넘겨 0.5 같은 값도 됨)이 저녁형. 개발용 NPC: 강말순 21.0, 오태식 21.5, 한서윤 22.0, 민지호 23.0, 류도현 0.5 |
| `NpcDecisionSettings.night_sleep_window_hours` | 8.0 | 잠드는 시각부터 이만큼(달력 시간) 안에만 밤잠을 시작할 수 있다. 그보다 오래 깨어 있었으면 그 밤은 놓친 것이고 낮잠 규칙만 남는다 |
| `NpcBehaviourSettings.sleep_until_fatigue` | 0.0 | 밤잠에서 스스로 일어나는 fatigue(낮잠은 전과 같이 `rest_until_fatigue` 5) |
| `NpcActionDefinition.requires_bedtime` | `sleep`만 켬 | 아래 "밤잠" 선행조건 |
| `NpcActionDefinition.yields_to_danger_need` | `sleep`·`rest` 켬 | 아래 "위험하면 깬다" |

출하 행동 표(§17.6)에서 바뀐 줄과 새 줄:

| action_id | 라벨(수행/이동) | 고정 우선순위 | base | 욕구 항 | 환경 항 | 선행조건 | 최소 지속 |
|---|---|---|---|---|---|---|---|
| `sleep`(새로) | sleep / walk | 45 | 0.55 | fatigue × 0.5 | - | 긴급도 ≥ 0.1, `requires_bedtime`, `yields_to_danger_need`, `runs_until_done` | 30초 |
| `rest`(낮잠이 됨) | sleep / walk | 40 | 0 | fatigue × 1.0 | 없앰(전에는 22~6시 × 0.3) | 긴급도 ≥ **0.7**(전에는 0.3), `yields_to_danger_need`, `runs_until_done` | 30초 |

**밤(`NpcBedtime`, 순수 함수)**: "밤"은 잠드는 시각에서 다음 잠드는 시각까지의 달력 하루다. `night_of(world_time, day_length, bedtime_hour)`는 그 번호(월드 첫 잠드는 시각 전이 0, 그 뒤 1, 2, …), `is_bedtime(world_time, day_length, bedtime_hour, window_hours)`는 잠드는 시각부터 창 길이 안인지다. 둘 다 행동 시간대와 같은 여유(`NpcUtilityScorer.HOUR_EPSILON`)를 둬서, 저장이 달력 시각 끝자리를 반올림해도 경계 틱의 결정이 갈리지 않는다.

**밤잠(`sleep`)**: `requires_bedtime` 행동은 (1) 지금이 그 NPC의 `is_bedtime`이고 (2) `NpcDecisionComponent.last_sleep_night`가 지금의 `night_of`보다 작을 때만 후보다. 아니면 결정 기록의 거부 사유가 `not_bedtime` / `slept_tonight`이다. 실행기가 밤잠의 완료(`action_done`)를 보고하면 결정 함수가 `last_sleep_night`에 그 밤 번호를 적는다. 그래서 **하룻밤에 한 번**이고, 중간에 끊긴 밤잠(도주, 목마름)은 적히지 않아 같은 밤 창 안에서 다시 잠자리로 돌아간다. 잠드는 시각에 맞춘 타이머는 따로 없다: 평소 결정 주기(가까운 NPC 2초, 먼 NPC 10초 = 달력 48초~4분)에 후보가 된다. `runs_until_done`이라 한번 잠들면 자기 선행조건(긴급도 0.1)과 다른 후보를 다시 보지 않고, 실행 계층이 `rest_check_period_sec`마다 보다가 fatigue ≤ `sleep_until_fatigue`(0)일 때 끝낸다. 점수는 잠드는 시각에 fatigue 0.7 이상이어도 낮잠보다 밤잠이 높게 잡았다(0.55 + 0.5f > f + 흔들림 0.02).

**자는 곳**(`NpcBehaviours`, §17.8): 쉬기와 같이 비어 있는 bed 지점(자기 집 건물 먼저, 집 타일에 가까운 것)으로 걸어가 눕는다. 빈 침대가 없으면 낮잠은 전처럼 제자리에서 자고, **밤잠은 집 타일(`home_building_id` + `home_tile_offset`)까지 걸어가서** 잔다(이미 그 타일이거나 이 맵에 집이 없으면 제자리). 걷는 동안은 `walk`, 누우면 `sleep` 라벨이고 `NpcNeeds` 활동이 `sleeping`이 된다(2026-11-23부터. fatigue가 `sleep_fatigue_hours_from_max` 속도로 내려가 낮잠 `resting`보다 느리다). 횟수는 `counts.sleep` / `counts.sleep_cut`으로 따로 센다.

**낮잠(`rest`)**: 밤잠과 상관없이 fatigue 긴급도 0.7(= 70, 주의 40과 위험 75 사이) 이상일 때만 후보다. 시간대 항은 없앴다. 일어나는 기준은 전과 같다(fatigue ≤ 5). **밤잠을 시작할 수 있는 동안에는 낮잠이 후보가 아니다**(거부 사유 `bedtime_now`): 잠드는 시각에 많이 피곤해도 낮잠이 아니라 밤잠을 자고, 자고 있던 낮잠은 잠드는 시각이 되면 `runs_until_done` 보호가 풀려 밤잠으로 바뀐다(침대에서 일어났다가 다시 눕는다). 이게 없으면 잠드는 시각 직전에 시작한 낮잠이 끝날 때까지(달력 2시간쯤) 잠드는 시각이 밀린다.

**위험하면 깬다**: 플레이어의 잠(§14.25: 체력·목마름·배고픔·감염 위험에 깨고, 그 위험 중에는 눕지 못함)에 맞춘 것이다. NPC에게는 체력·감염이 아직 없다(F-25).
- 보이는 좀비: 전부터 있던 하드 인터럽트(§17.6)가 자는 NPC도 깨워 도주시킨다. 시야 규칙은 깨어 있을 때와 같다(15m, 구조물이 가리면 못 봄, 방향 없음). 위협 센서가 0.5초마다 본다.
- 다른 욕구(목마름·배고픔)가 위험 범주(75)에 듦: 욕구 경계 인터럽트로 결정이 오고, `runs_until_done` 보호가 풀려 평소 선택으로 간다(P4-172). `yields_to_danger_need` 행동은 그때 "그 욕구에 답하는 선택 가능한 행동이 재시도 쿨다운 중이 아니면" 후보가 아니다(`need_in_danger`). 그래서 일어나 마시거나 먹고, 끝나면 같은 밤이면 다시 잔다. 먹을 것이 없어 먹기가 방금 실패했으면(쿨다운 중) 굶은 채로 다시 눕는다: 잠을 영영 못 자는 일은 없다. 쿨다운이 끝나면 다시 깨서 먹으러 가 본다.
- 최소 지속(30초) 안에는 욕구 위험으로 깨지 않는다(하드 인터럽트는 깨운다).

**저장**: `decision` 구성 요소 스키마 2. `last_sleep_night`(정수, -1 = 아직 없음)가 더해졌다. 스키마 1 문서(이 키 없음)는 그대로 읽고 -1로 둔다. 진행 중인 밤잠·낮잠은 전부터 저장되던 `decision.action_id`·`behaviour`(행동, 단계, 타이머, 지점)와 `needs.activity`로 복구된다. 새 월드 문서는 없다.

**테스트**: `tests/unit/npc_decision_test.gd`의 F-6 절(밤 번호와 창, 출하 데이터, 아침형·저녁형이 각자 시각에 잠자리에 듦, 끝까지 자고 하룻밤에 한 번·낮잠 문턱, 위험에 깨고 다시 잠, 저장·옛 스키마), `tests/unit/npc_behaviour_test.gd`(밤잠은 fatigue 0까지·낮잠은 5까지, 침대 없으면 집 타일), `tests/unit/npc_sleep_test.gd`(전용 서버 조립에서 개발용 NPC 5명의 첫 하루와 그 밤).

### 17.12 NPC 체력·피해·죽음·좀비화(F-25, 단계 `health`, 구성 요소 `vitals`)

사용자 지시(2026-11-23) "유저가 발견했을 때 포섭을 할 지 죽일지는 유저 선택"과 "죽은 NPC가 좀비도 될 수 있게"에 대한 답 "그렇게 해"의 구현이다. docs/13 §16.3 D3("Phase 4에서는 죽지 않는다, 좀비는 NPC를 목표로 삼지 않는다")은 이 절로 바뀌었다. 수치와 세부 규칙은 임시다(docs/15 §22, F25-001~F25-012). 생존 우선 결정·싸우기(F-29), 플레이어를 공격하는 NPC(F-32), NPC끼리 치료는 이 절에 없다.

**코드**

| 파일 | 역할 |
|---|---|
| `scripts/domain/npc/health/npc_vitals.gd` | 구성 요소 `vitals`(스키마 1): 체력, 상처(`Wound`), 감염(`InfectionState`), 죽은 시각·원인·죽인 쪽, 일어나는 시각, 자가 치료 가능 시각 |
| `scripts/domain/npc/health/npc_health.gd` | 단계 `health`(NPC 단계 중 마지막): 피해, 감염 노출, 치료, 시간 진행, 죽음, 시체, 좀비화 |
| `scripts/domain/npc/health/npc_health_settings.gd` | 플레이어 수치가 아닌 규칙(`data/tuning/npc_health_settings.tres`) |
| `scripts/domain/zombie/zombie_target_source.gd`, `npc_zombie_targets.gd` | 좀비가 플레이어 말고 볼 수 있는 대상(좁은 접점) |
| `scripts/domain/combat/melee_target_source.gd`, `npc_melee_targets.gd` | 근접 공격이 좀비 말고 맞힐 수 있는 대상(좁은 접점) |

`CompositionConfig.npc_health`가 `null`이면 아무것도 설치되지 않는다(NPC에 체력이 없고 좀비가 NPC를 보지 못함: 다른 것을 보는 테스트용). `from_defaults()`는 설정을 넣는다.

**체력·상처·감염은 플레이어 규칙을 그대로 쓴다**(`SurvivalSettings`):

- 최대 체력 `max_health`, 상처 심각도 = 피해 / `wound_severity_reference_damage`, 출혈 시작 조건 `wound_starts_bleeding`, 상처 수 상한 `max_wounds_per_player`.
- 달력 시간으로 흐른다. 출혈 중이거나 감염 단계의 체력 손실이 있으면 체력이 줄고, 둘 다 없을 때만 체력이 회복되고 상처가 낫는다. 출혈은 붕대 없이는 멈추지 않는다(플레이어와 같다, F25-003).
- 감염: 노출 확률 `infection_chance(노출 종류)`를 **그 NPC의 저장되는 RNG**로 굴린다. 단계(LATENT → EARLY → PROGRESSING → SEVERE → TERMINAL)와 단계 길이·단계별 체력 손실도 플레이어와 같다. TERMINAL이 끝나면 죽는다(원인 `infection`).
- 한 틱은 감염 단계 경계와 죽는 순간에서 잘라 계산하므로 결과가 틱 길이에 기대지 않는다.
- NPC의 허기·갈증은 아직 체력을 깎지 않는다(F25-005). NPC는 스태미나가 없다.

**누가 NPC를 다치게 하나**

| 누가 | 경로 | 규칙 |
|---|---|---|
| 좀비 | `ZombieService.add_target_source(NpcZombieTargets)` | 살아 있고 깨어 있는(ACTIVE 셀) NPC를 플레이어와 **같은 규칙**(시야 거리·각도·선 차단, 추격·놓침, 공격 사거리·대기·쿨다운, 물기 확률·피해량·부위)으로 보고 쫓고 문다. 가장 가까운 보이는 대상을 고르고 같은 거리면 플레이어가 먼저다. NPC의 보임 배율은 1.0(자세 없음). 대상 ID는 `ZombieState.target_player_id`에 그대로 들어가므로 좀비 저장 형식은 바뀌지 않았다 |
| 플레이어 근접 공격 | `CombatService.add_target_source(NpcMeleeTargets)` | 요청·검증·쿨다운·스태미나·소음·내구도는 좀비를 칠 때와 같다. 호 안에 **좀비가 있으면 좀비가 먼저**이고, 없을 때 가장 가까운 NPC가 맞는다(F25-006). 피해 = 같은 공식. 상처 종류는 날붙이·도끼 = 열상, 둔기·맨손 = 타박상. 부위는 `melee_body_part`(몸통) |

깨어 있지 않은 NPC(셀이 시뮬레이션되지 않음)는 맞지도 치료받지도 않는다(D4: 그대로 멈춰 있다).

**치료**

- 플레이어: 기존 "다른 사람에게 쓰기" 요청(§14.27)의 대상에 NPC ID를 넣는다. 붕대(`treat_bleeding_wound_count`)와 치료제(`cures_infection`)만 된다(음식·물은 `not_usable_on_others`). 거리는 `treat_range_m`, 거절 사유는 플레이어 때와 같다: `target_unavailable`(모르는 ID, 멈춰 있는 NPC), `target_dead`, `target_too_far`, `not_bleeding`, `not_infected`, `too_late`(`infection_treatment_max_stage` 뒤). 거절되면 아이템은 줄지 않는다. NPC 대상에는 치료 알림(target/public notice)을 보내지 않는다.
- NPC 스스로(**F-29부터 이 규칙은 `npc_scavenge`가 없는 구성에서만 돈다. 기본 구성에서는 결정 계층의 행동 `treat`가 한다, §17.14**): 출혈 중이거나 치료 가능한 단계의 감염이면, 들고 있는 것 중 맞는 첫 아이템(칸 순서)을 하나 쓴다. `self_treat_cooldown_world_sec`(달력 240초)에 한 번만 살핀다. 점수로 고르는 행동이 아니라 이 단계의 규칙이라서 하던 일을 멈추지 않는다(F25-004).
- 클라이언트: 붕대·치료제 키를 "다른 사람에게" 방식으로 누르면 카메라 방향·거리 안의 살아 있는 NPC도 후보가 된다(`TreatTargetPolicy`에 NPC 줄을 더해 넘김). 거래 요청 후보에는 들어가지 않는다.

**죽음** (체력 0 또는 감염 끝)

1. `vitals`에 죽은 시각(달력), 원인(`combat`·`bleeding`·`infection`·`bleeding_infection`), 죽인 쪽 ID를 적는다.
2. 들고 있던 것을 전부 그 자리 바닥에 둔다(`InventoryService.drop_all_items`, 죽은 플레이어와 같다: ADR-012. 사라지지 않고 누구나 주울 수 있다).
3. 일어날지 정한다(아래).
4. NPC를 영영 재운다: `NpcComponent.blocks_simulation()`(새 계약)이 참인 NPC는 깨어나지 않는다. `NpcService.refresh_simulation()`이 바로 재우므로 스케줄러·결정·실행·욕구 단계는 그 NPC를 "시뮬레이션되지 않는 셀의 NPC"로 본다(코드 변경 없이 판단과 이동이 멈춘다).
5. 죽음을 볼 수 있던 깨어 있는 NPC(`witness_range_m` 30 m 안, 선이 막히지 않음)는 기억 `npc_died`(관찰 `witnessed`, 모두 같은 event id, 참가자: 죽은 NPC = target, 죽인 플레이어·NPC = actor, 태그 `death`·`killed_by_player`·`killed_by_zombie`·`turned`)를 남기고 감정 fear +0.4, grief +0.3을 받는다. 관계 점수 등 사회 규칙은 없다(F25-007).
6. 신호 `NpcHealth.npc_died(npc_id, cause, killer_id)`.

엔티티는 **시체**로 월드에 남는다(위치 그대로, 셀 문서에 저장, 인구 목록에 남음). 시뮬레이션되는 셀에서만 다음이 일어난다:

- 일어나는 시체: `rise_at_world_time`이 되면 그 자리에 좀비 하나를 만든다(`ZombieService.spawn_zombie(world, 위치, 방향, look)`: 기존 공개 함수 하나만 쓴다). 성공하면 NPC를 월드에서 뺀다(`remove_npc`, ID 은퇴). 거절(좀비 상한)되면 시체는 남고 `rise_retry_world_sec` 뒤 다시 시도한다. NPC 정의의 외형을 복사하고 생전과 같은 직업·배경 규칙으로 `PersonOutfit.pick(npc_id, PersonOutfit.job_for(definition))`의 결과를 쓴다. 외모만 허용하며 생전 이름·`npc_id`·`player_id`는 좀비에 저장하거나 전송하지 않는다(ADR-009, §14.12).
- 일어나지 않는 시체: `body_remove_delay_world_sec` 뒤에 뺀다.

빠진 NPC의 ID는 은퇴(묘비)하고, 월드 저장의 명단 기록(`rosters.<id>.npcs`)은 그대로 남는다. 그래서 죽은 명단 NPC는 재시작해도, 명단이 커져도 다시 배치되지 않는다.

**좀비화 규칙(임시, [사용자 확인 필요]: docs/15 F25-001·F25-002)**: 감염된 채 죽었거나(원인과 무관), 죽을 때 상처 중에 좀비에게 물린 상처(`bite`)가 있으면 일어난다. 확률 `rise_chance` 1.0, 지연 `rise_delay_world_sec` 달력 1440초(게임 24분, 실제 1분). 설정으로 둘 다 끌 수 있다.

**저장** (`vitals`, NPC 문서의 구성 요소 칸, 셀 문서에 들어감)

```
{schema_version: 1, health, injuries: [Wound.to_dict()], infection: InfectionState.to_dict(),
 died_at_world_time (-1 = 살아 있음), death_cause, killer_id,
 rise_at_world_time (-1 = 일어나지 않음), self_treat_ready_at_world_time,
 exact: {health, died_at, rise_at, self_treat_ready_at, infection_elapsed, severities: [...]}}
```

- `exact`는 이어지는 계산에 쓰이는 수의 비트다(`FloatBits`, docs/15 P4-281): 저장·재시작한 서버의 체력이 멈추지 않은 서버와 비트까지 같다.
- 옛 문서(이 구성 요소가 없던 NPC)는 구성 요소 계약대로 `on_created()`를 받는다: 체력 가득, 상처·감염 없음. 이것이 옛 저장의 이전이다. 월드·셀 문서 스키마 번호는 바뀌지 않았다.
- 잘못된 문서(체력 범위 밖, 죽은 시각과 체력이 어긋남, 상처·감염 모양 오류, 모르는 버전)는 그 NPC를 싣지 않는다(구성 요소 계약).
- 셀이 메모리에서 나가면 다친 NPC·시체는 그대로 저장되고, 돌아오면 그대로 이어진다(멈춰 있던 동안은 출혈도 시체의 시간도 흐르지 않는 것처럼 보이지만 시각은 달력 절대값이라, 돌아왔을 때 일어날 시각이 지났으면 그 틱에 일어난다).

**복제와 공개 범위** (`PROTOCOL_VERSION` 20)

- 공개 NPC 줄(§17.5)에 여덟째 값 **상태**가 붙었다: `ok`·`hurt`(출혈 중이거나 체력이 `hurt_health_fraction` 50% 이하)·`dead`. 바뀌면 `npc_condition_changed {npc_id, world_time, condition}`(채널 0, 행동 라벨과 같은 방식). 체력 수치, 상처, 감염, 죽인 쪽, 일어날 시각은 서버 밖으로 나가지 않는다(`NpcNetProtocol`이 허용 목록).
- 좀비 이벤트(`zombie_detected`·`zombie_state_changed`·`zombie_attacked`)의 `target_id`가 NPC ID일 수 있다. NPC가 대상이면 비공개 값(`target_health_after`, `infection`)은 누구에게도 가지 않는다(받을 주인 피어가 없다).
- 전투 이벤트 `melee_attack`의 `target_id`가 NPC ID일 수 있다. NPC를 맞힌 이벤트는 공격자와 그 NPC를 알고 있는 피어(`NpcNetModule.knows_npc`)에게 간다.
- 화면: 다친 NPC는 이름표 뒤에 " (부상)", 죽은 NPC는 " (사망)"이 붙고 캡슐이 눕는다(자리 표시 그림이다. 미술 승인이 아니다).

**비용**: 멀쩡한 NPC는 이 단계가 보지 않는다. 틱마다 드는 것은 다친 NPC와 시체뿐이다. 측정(`tests/unit/npc_health_test.gd`, 이 PC, 헤드리스): 다친 NPC 50명에 틱당 약 0.45 ms(대부분 셀 저장 표시). 실제 서버 부하에서의 측정은 하지 않았다.

**테스트**: `tests/unit/npc_health_test.gd`(규칙·좀비·근접·치료·죽음·목격·저장·재시작·셀 해제·옛 문서·측정), `tests/integration/npc_health_net_test.gd`(실제 ENet: 상태 복제, 클라이언트의 근접 공격·붕대, 좀비 공격 이벤트), `tests/unit/npc_net_state_test.gd`(전선 형식·거울·이름표).

### 17.13 혼자 사는 NPC의 집(F-28, 구성 요소 `home`)

사용자 지시(2026-11-23) "npc는 랜덤 집에서 혼자 버티고 살아남는 형태 ... 거처를 바꿔다닐 수도 있음"과 "일 할수도 있고 자유롭게"의 첫 구현이다. §17.1의 "명단 NPC는 정의가 가리키는 집 자리에 놓인다"와 §17.8의 "근무 시간대에 일터로 간다"는, 생성 맵(§15.3.1)이 있는 월드에서는 이 절로 바뀐다. 수치와 세부 규칙은 임시다(docs/15 §24, F28-001~F28-012). 수색·싸우기(F-29)는 §17.14에 있고, 이사(F-30), 발견과 대화(F-31), 포섭(F-32)은 아직 없다.

**한 줄 요약**: 생성 맵이 있는 월드에서 명단 NPC는 각자 월드 시드로 고른 생성 건물 하나에 혼자 산다. 그 건물에서 쓰는 자리(침대·물·음식 보관함)는 건물 모양에서 계산하고, 음식은 그 건물 보관함에 든 것뿐이며, 일터가 없어서 출근하지 않는다.

**코드** (`scripts/domain/npc/homes/`)

| 파일 | 역할 |
|---|---|
| `npc_home.gd` | 구성 요소 `home`(스키마 1): 이 NPC의 집이 어디서 왔는지. `definition`(정의가 가리키는 손으로 만든 맵의 집·일터) 또는 `generated`(생성 건물 id와 집 타일) |
| `npc_home_layout.gd` | 건물 하나에서 집 타일·침대·물·음식 자리를 계산한다(순수 함수, 저장하지 않음) |
| `npc_home_picker.gd` | 생성기에게 물어 NPC 한 명이 살 건물을 고른다(순수 함수) |
| `npc_homes.gd` | 위 셋을 묶는 조회 창구: NPC의 집·일터 위치, 생성 건물의 자리. `NpcService`·`NpcExecutor`·`NpcBehaviours`가 같이 쓴다 |
| `npc_home_settings.gd` | 설정(`data/tuning/npc_home_settings.tres`, `CompositionConfig.npc_homes`) |

**언제 혼자 사나**: `NpcHomeSettings.lone_homes`가 켜져 있고(기본) 월드에 생성 맵이 있을 때(`CompositionConfig.procedural_map`, 전용 서버는 있음). 생성 맵이 없는 월드(대부분의 테스트·도구)에서는 전과 똑같이 정의가 가리키는 개발 맵의 집에 놓이고, 개발 맵 자리(`npc_spots`)·일터·채워 둔 식량을 쓴다. NPC 행동 일반을 보는 테스트는 이 통제된 구성을 그대로 쓴다.

**집 고르기** (`NpcHomePicker.pick(정의 id, 이미 잡힌 건물들)`)

- 입력이 같으면 결과가 같다: 생성기(월드 시드), 설정, 정의 id, 이미 잡힌 건물 목록. 난수는 `sha256("f28|home|<월드 시드>|<정의 id>")`로 만든 생성기 하나만 쓴다. 그래서 같은 시드의 월드는 언제 물어도 같은 집을 주고, 명단 뒤에 NPC가 더해져도 앞사람의 집은 바뀌지 않는다.
- 한 건물에 한 명: 이미 잡힌 건물은 고르지 않는다.
- 집 먼저: `home_building_types`(기본 `house`)인 건물만 찾고, 하나도 못 찾았을 때만 종류를 가리지 않는다. 보관함이 하나 이상 있고 집 배치(아래)가 나오는 건물만 대상이다.
- 흩어 놓기: 천 명 중 `countryside_per_mille`(300)명은 마을 밖(마을 사이 길 옆 셀의 건물)에 산다. 비율을 정확히 지키므로 10명이면 4·7·10번째가 시골이다. 나머지는 지금까지 NPC가 가장 적게 사는 마을로 간다(같으면 정의 id에서 나온 순서). 마을이 남아 있는 동안 한 마을에 둘이 살지 않는다.
- 비용 상한: 마을 하나당 셀 `cell_attempts`(64)개, 시골도 길 따라 64개까지만 계획을 묻는다. 맵 전체를 계획하지 않는다.
- 기본 시드(20261123)·명단 10명의 결과: 마을 7곳에 한 명씩 + 시골 3명, 계획한 셀 51개, 6~7ms.

**집 배치** (`NpcHomeLayout.of(건물)`): 건물의 크기·바깥문·보관함 자리만으로 정한다. 보관함이 있는 타일과 바깥문 바로 안쪽 타일은 쓰지 않는다.

| 자리 | 규칙 | 자리 id |
|---|---|---|
| 침대 | 바깥벽을 따라 있는 빈 타일 중 바깥문에서 가장 먼 것 | `<건물 id>_bed` |
| 물 | 바깥벽을 따라 있는 빈 타일 중 바깥문에 가장 가까운 것(침대 제외) | `<건물 id>_water` |
| 집 타일 | 남은 빈 타일 중 건물 한가운데에 가장 가까운 것: NPC를 놓는 곳, 배회의 중심, 침대가 없을 때 자는 곳 | — |
| 음식 | 건물의 보관함마다 하나, 보관함이 서 있는 타일 | `<건물 id>_food_<보관함 번호>` |

같은 거리면 x가 작은 쪽, 그다음 z가 작은 쪽이다. 침대와 물은 한 번에 한 명(예약), 음식 보관함은 아니다. 일하는 자리는 없다. 기본 맵의 건물 4361채 모두에서 배치가 나온다(테스트가 전부 확인).

자리는 어디에도 저장하지 않고 필요할 때 계산한다: `NpcExecutor`는 자리 id가 손으로 만든 자리 목록에 없으면 `NpcHomes.generated_spot(id)`에 묻고, 거기서 건물 id를 떼어 생성기의 그 셀 계획에서 배치를 만든다(건물 256채까지 캐시). 생성 건물의 자리는 `free_spot_ids`·`spot_ids`에 건물 id를 줄 때만 나온다(수천 채를 늘어놓지 않는다). 예약·저장되는 자리 id·깨어날 때 되찾기는 기존 규칙 그대로다.

**놓기** (`NpcService.ensure_seeded`, 새 월드를 만들 때와 저장된 월드를 시작할 때)

1. 명단의 정의마다 집을 고르고 월드 저장의 명단 기록 `homes`에 적는다.
2. NPC마다: 집 셀을 올린다(`load_cell_now`) → 그 셀의 생성 건물을 **끝까지 짓는다**(`ProceduralMapService.finish_cell_now`: NPC를 벽이 나중에 생기는 집에 넣지 않는다) → 집 타일에 NPC를 만든다 → `home` 구성 요소에 건물 id와 집 타일을 적는다 → 그 건물의 보관함을 수색한 것으로 만든다(`ContainerService.search_now`: 플레이어가 처음 열 때와 같은 시드로 루팅을 굴린다) → 보관함 하나에 집 식량(`stock_item_id` × `stock_units`, 기본 전투식량 6단위)을 넣는다.
3. 올린 셀을 저장하고 내린다(기존 `_release`). 서버가 시작될 때 메모리에 남는 NPC는 없다.

집 식량은 NPC를 그 집에 넣을 때 한 번뿐이고 다시 채우지 않는다(개발 맵 음식 자리의 "처음 한 번 40단위"는 생성 집에 쓰지 않는다). 고를 건물이 없으면(생성 맵이 비어 있음) 그 NPC는 정의의 집에 놓이고 경고가 남는다.

**행동** (`NpcBehaviours`)

- 생성 집에 사는 NPC는 **그 건물의 자리만** 쓴다: 먹기는 그 건물 보관함, 마시기는 그 건물의 물, 낮잠·밤잠은 그 건물의 침대(없으면 집 타일). 2km 떨어진 개발 맵의 자리를 "가장 가까운 자리"로 고르지 않는다.
- 배회의 중심과 "집으로 가서 자기"의 집은 `home` 구성 요소의 집 타일이다. 배회 반경(`wander_radius_m` 8m)은 그대로다.
- **일**: 행동 `work`와 그 정의(8~18시)는 그대로 남아 있다(F-19·F-20에서 쓴다). 다만 일터가 있어야 후보가 되는데(`requires_job`), 일터는 "정의의 집에 사는 NPC의 정의가 가리키는 일 건물"뿐이다(`NpcHome.has_work_place`). 생성 집에 혼자 사는 NPC는 일터가 없어서 결정 계층이 `no_job`으로 빼고, 일터로 걸어가지 않는다. 개발 맵의 집에 사는 NPC(생성 맵 없는 월드)는 전처럼 출근한다.
- 물은 기존 규칙대로 마르지 않는다(P4-5b). 혼자 버티는 설정에 맞는지는 사용자 결정이다(docs/15 F28-006).

**이전 월드** (개발 맵의 집에 NPC를 놓았던 저장)

- 시작할 때 명단 기록에 `homes`가 없는 정의에 집을 골라 적는다(NPC를 새로 만들지 않는다).
- 그 NPC가 메모리에 들어오면(셀이 올라오면) 대기 줄에 서고, `NpcService.step`이 **틱마다 한 명씩** 옮긴다: 새 집 셀을 올리고 끝까지 짓고, NPC를 집 타일에 놓고, 위의 "놓기" 2번 뒷부분(구성 요소·수색·집 식량)을 한다. 옮긴 뒤 `home` 구성 요소가 `generated`이므로 다시 옮기지 않는다(기록은 NPC 자신에게 있다).
- 하던 행동을 취소하지 않는다: 걷던 NPC는 다음 걸음에서 길이 끊겨 실패하고 다시 결정한다. 죽은 NPC(시체)는 옮기지 않는다.
- `relocate_existing`을 끄면 이미 놓인 NPC는 그대로 두고, 그 뒤 명단에 더해진 NPC만 생성 집을 받는다.

**저장** (프로토콜 변경 없음, `PROTOCOL_VERSION` 그대로)

- NPC 문서의 구성 요소 `home`(스키마 1): `{source: "definition"}` 또는 `{source: "generated", building_id, tile: [x, z]}`. 이 구성 요소가 없는 옛 NPC 문서는 `definition`으로 읽는다.
- 월드 문서 `systems.npc.rosters.<명단 id>.homes`: `{정의 id: 건물 id}`. 생성 집을 받은 정의만 있다. 없는 옛 저장은 그대로 읽는다. NPC가 나중에 이사하면(F-30) 바뀌는 것은 NPC의 `home` 구성 요소이고, 이 기록은 "처음 어디에 놓았는지"다.
- `NpcService`·셀 문서의 스키마 번호는 그대로다(키가 늘었을 뿐).

**다른 시스템에 더한 것**: `ProceduralMapGenerator.parse_building_id`·`building_by_id`·`cell_size_m`(배치는 바뀌지 않음: `GENERATOR_VERSION` 그대로), `ProceduralMapService.finish_cell_now`, `ContainerService.search_now`·`container_id_of_source`.

**비용** (측정은 docs/15 §24.1): 먼 집의 NPC는 셀과 함께 메모리 밖에 있어서 틱 비용이 0이다(단계가 볼 NPC가 없다). 월드를 만들 때 한 번 셀 10개를 올려 짓고 저장한다.

**테스트**: `tests/unit/npc_lone_home_test.gd`(설정, 건물 4361채의 배치, id 되읽기, 고르기의 흩어짐·재현, 새 월드의 배치·디스크·재시작·같은 시드, 끄기, 이전 월드 옮기기 한 번, 생성 집에서의 하루). 개발 맵의 집에 사는 통제된 구성은 기존 테스트가 그대로 본다(`npc_cell_persistence_test`, `npc_behaviour_day_test`, `phase4_acceptance_test` 등: 바꾸지 않았다).

### 17.14 생존 우선 결정과 수색(F-29, 구성 요소 `scavenge`, 행동 `scavenge`·`treat`·`fight`)

사용자 지시(2026-11-23) "npc는 자유의지가 있으며 생존을 최우선 시 함"의 구현이다. 기존 계획의 F-15(식량 구하기)와 F-16(위협 기억과 피하기)을 흡수한다. 수치와 세부 규칙은 전부 임시다(docs/15 §25, F29-001~F29-016). 이사(F-30), 발견과 대화(F-31), 포섭과 적대·플레이어 공격(F-32)은 이 절에 없다.

**한 줄 요약**: 혼자 사는 NPC는 먹을 것·치료제·무기가 모자라면 집 주변 생성 건물의 보관함을 뒤져 쓸 만한 것을 들고 집으로 돌아온다. 좀비를 본 곳과 물린 곳을 기억해서 한동안 그 근처 건물은 가지 않는다. 다치면 가진 붕대로 스스로 치료하고(행동), 좀비가 붙었는데 도망이 막히거나 따돌리지 못하면 가진 것 중 가장 좋은 근접 무기로 싸운다.

**코드** (`scripts/domain/npc/scavenge/`)

| 파일 | 역할 |
|---|---|
| `npc_scavenge_settings.gd` | 설정(`data/tuning/npc_scavenge_settings.tres`, `CompositionConfig.npc_scavenge`). null이면 이 절 전체가 꺼지고 NPC는 F-28까지의 모습 그대로다 |
| `npc_scavenge_state.gd` | 구성 요소 `scavenge`(스키마 1): 진행 중인 수색(단계·건물·보관함 번호), 다녀온 건물 목록, 마지막으로 본 집 재고 |
| `npc_survival_sense.gd` | 조회 창구: 가진 것·모자란 정도·스스로 치료할 수 있는지·위험 기억. 결정 계층과 행동 계층이 같이 묻는다. 자기 상태는 없다 |
| `npc_scavenging.gd` | 수색 한 번(건물 고르기 → 보관함 뒤지기 → 집에 넣기). `NpcBehaviours`의 도우미 |
| `npc_fighting.gd` | NPC의 근접 공격 한 번. `NpcBehaviours`의 도우미 |

**생존 우선: 무엇이 무엇보다 먼저인가**

결정 계층(§17.6)은 그대로 "하드 인터럽트 → 점수 비교"다. F-29가 더한 것:

| 순서 | 무엇 | 어떻게 |
|---|---|---|
| 1 | 보이는 좀비에게서 도망 | 기존 하드 인터럽트. 혼자 사는 NPC는 집이 위협에서 `flee_home_min_threat_distance_m`(8m) 이상 떨어져 있고 위협 쪽이 아니면 **집으로** 뛴다(아니면 전처럼 위협 반대쪽 12m) |
| 2 | 몰렸으면 싸움 | 새 하드 인터럽트 `cornered`(아래). 도망보다 뒤가 아니라 "도망이 안 될 때"만 |
| 3 | 스스로 치료 | 행동 `treat`: 다쳤고(출혈, 치료 가능한 감염) 맞는 아이템을 들고 있을 때만 후보. 기본 점수 1.0이라 어떤 욕구보다 먼저다(4초면 끝난다). 끝까지 가는 행동(잠·수색)도 이것 때문에 멈춘다 |
| 4 | 먹기·마시기 | 기존. 욕구 긴급도 그대로(0.25부터 후보, 위험 단계는 0.75 이상) |
| 5 | 잠 | 기존 밤잠·낮잠 |
| 6 | 수색 | 행동 `scavenge`: 점수 = 0.02 + 0.55 × 모자란 정도 + 0.12 × 성격(성실성·위험 감수의 평균) + 0.04 × 낮(6~20시). 최대 0.73이라 위험 단계의 배고픔·목마름(0.75 이상)이 이긴다. 모자란 것이 없어도 성실하거나 대담한 NPC는 배회 대신 둘러보러 나간다(0.02~0.18 대 배회 0.1~0.17) |
| 7 | 자유 활동 | 배회(0.1~0.17). 혼자 사는 NPC의 `work`는 여전히 `no_job`(F28-009) |

새 행동 셋은 난수를 뽑지 않는다(`NpcActionDefinition.draws_jitter = false`). 평가 한 번에 "행동 하나당 난수 하나"라는 기존 규칙이 Phase 4의 일곱 행동에만 남아서, 행동을 더해도 이전 월드·기존 테스트의 NPC가 뽑는 난수 순서가 바뀌지 않는다.

행동 정의에 더한 필드: `need_is_supply_shortage`(욕구 항이 "모자란 정도"), `requires_lone_home`(혼자 사는 NPC만: 거절 코드 `not_lone`), `requires_treatment`(치료할 것과 치료할 물건이 있을 때만: `nothing_to_treat`), `draws_jitter`. 설정 `NpcDecisionSettings.fight_action_id`(기본값은 비어 있고 배포 설정 파일이 `fight`).

**모자란 정도** (`NpcSurvivalSense.supply_shortage`, 0~1)

아이템은 정의가 하는 일로 나눈다: 음식(배고픔을 줄임), 음료(목마름만 줄임), 치료제(붕대·치료약), 무기(근접 무기를 주는 아이템). 그 밖은 NPC에게 아직 쓸모가 없다.

- 음식: 1 − (들고 있는 음식 + 집 보관함의 음식) / 원하는 양. 원하는 양은 `food_target_units`(8) × (0.5 + 성실성)이라 4~12단위다.
- 치료제: 원하는 수(`medical_target_units` 1)보다 적으면 `medical_shortage_weight`(0.5). **출혈 중인데 하나도 없으면 1.0.**
- 무기: 들고 있는 무기가 없으면 `weapon_shortage_weight`(0.3).
- 셋 중 가장 큰 값이다. 혼자 살지 않는 NPC는 0.

집 재고는 집 보관함이 메모리에 있는 동안 직접 세고, 달라졌으면 구성 요소에 적어 둔다(`home_food_units`·`home_medical_units`). 집 셀이 메모리에 없을 때는 적어 둔 값을 쓴다.

**수색 한 번** (`NpcScavenging`, 행동 `scavenge`)

1. 중단된 수색의 짐(음식·음료·남는 무기)을 들고 있으면 집으로 가서 넣는다. 그것이 그 한 번이다.
2. 건물을 고른다. **자기 집 먼저**(한 번): 집 보관함에서 치료제와 무기만 꺼내 든다(음식은 먹는 자리에 둔다). 그다음부터는 아래 "어느 건물"의 규칙.
3. 건물의 보관함을 놓인 순서대로 돈다: 그 타일로 걸어가서 `search_duration_sec`(4초) 서 있다가 뒤진다. 루팅은 플레이어가 처음 열 때와 같은 시드로 그때 굴린다(`ContainerService.search_now`). 꺼내는 순서는 치료제 → 지금 든 것보다 좋은 무기(든 것은 그 보관함에 두고 온다) → 음식 → 음료. 음식과 음료는 **아직 원하는 만큼만** 꺼낸다(`wanted_food`·`wanted_drinks`: 동네를 싹 비우지 않는다). 인벤토리 칸(`inventory_slots` 4)이 차면 더 꺼내지 못한다.
4. 건물을 적는다: `empty`(쓸 것이 남지 않음), `left`(음식·음료가 남음: 더 원하지 않았거나 못 들었음), `blocked`(길을 못 찾음).
5. 집 타일로 걸어가 `stow_duration_sec`(3초) 뒤 음식·음료·남는 무기를 집 보관함에 넣는다. 가장 좋은 무기 하나와 치료제는 몸에 지닌다.

수색은 "끝까지 가는 행동"(`runs_until_done`)이다. 도중에 끝나는 경우: 좀비가 보임(도망), 다른 욕구가 위험 단계, 치료할 수 있게 됨(붕대를 찾음), 실행 계층의 실패. 중단돼도 들고 있던 것은 그대로 들고 있고 다음 수색이 1번으로 시작한다.

**어느 건물** (`NpcScavenging.pick_target`)

- 보관함이 하나 이상 있는 생성 건물 중 건물 한가운데가 집 한가운데에서 `radius_m`(55m) 안인 것. 길찾기 반경(60m)보다 작아야 한다(설정 검사).
- 그 건물의 셀이 **시뮬레이션 중이고 다 지어진** 것만. NPC는 월드가 돌지 않는 곳으로 가지 않고, 셀을 스스로 짓지 않는다.
- 뺀다: 자기 집, 다른 명단 NPC의 집(`NpcService.is_seeded_home`), `empty`로 적힌 건물, `blocked`로 적힌 지 `blocked_forget_days`(1일)가 안 된 건물, 위험하다고 기억하는 건물(아래). `left`로 적힌 건물은 음식이나 음료를 더 원할 때만 다시 간다.
- 남은 것 중 지금 서 있는 곳에서 가장 가까운 것. 위험 1.0은 `danger_cost_m`(60m)만큼 멀게 친다. 같으면 건물 id가 작은 쪽.
- 없으면 실패 `no_target`(재시도 대기 30초, 연속 실패마다 두 배, 최대 120초).
- 셀의 건물 목록은 생성기 계획에서 한 번 만들어 캐시한다(256셀까지). 셀을 올리지 않는다.

**위험 기억** (기억 구성 요소 `memories`를 그대로 쓴다, §17.4)

| 기억 | 언제 | 어디 | 중요도 | 태그 |
|---|---|---|---|---|
| `zombie_seen` | 결정 때 좀비가 보임(하드 인터럽트 판정과 같은 순간) | 좀비가 있던 자리 | 0.5 | `danger`, `zombie` |
| `hurt_by_zombie` | 좀비의 공격이 들어감(`NpcHealth.npc_damaged`, 출처가 `zombie_`) | NPC가 서 있던 자리 | 0.8 | `danger`, `hurt`, `zombie` |

- `zombie_seen`은 `danger_merge_radius_m`(10m) 안에 `danger_note_interval_world_sec`(달력 20분)보다 새 것이 있으면 또 만들지 않는다. 물리면 두려움 +`hurt_fear`(0.3).
- 둘 다 반감기 `danger_half_life_world_sec`(달력 12시간)로 옅어진다. "한동안"은 이것이다.
- 어떤 자리의 위험 = `danger` 태그 기억마다 (지금 강도 × 중요도 × 가까움)의 합. 가까움은 기억 자리에서 0m면 1, `danger_radius_m`(25m)에서 0.
- 건물 한가운데의 위험이 한도 이상이면 그 건물은 후보에서 빠진다. 한도는 `danger_avoid_threshold`(0.25) × 2^(2×위험 감수 − 1): 겁 많은 NPC는 0.125, 대담한 NPC는 0.5.
- 이 기억은 혼자 살지 않는 NPC에게도 생긴다(쓰는 곳은 수색뿐이다).

**스스로 치료** (행동 `treat`)

`treat_duration_sec`(4초) 서 있다가, 들고 있는 것 중 지금 도움이 되는 첫 아이템(칸 순서)을 하나 쓴다(`NpcHealth.apply_treatment`: 규칙은 F-25 그대로). 이 행동이 있는 구성에서는 체력 단계의 자동 자가 치료 규칙(§17.12 "NPC 스스로")이 꺼진다(`NpcHealth.self_treat_by_action`). `npc_scavenge`가 null인 구성은 전처럼 단계 규칙이 돈다.

**몰렸을 때 싸움** (하드 인터럽트 `cornered`, 행동 `fight`)

- 몰렸다 = 보이는 가장 가까운 좀비가 `fight_range_m`(1.6m) 안이고, **도망이 막혔거나**(도망 행동이 재시도 대기 중: 방금 실패했다) **도망이 안 통한다**(도망친 지 `fight_after_fleeing_sec`(1.5초)가 지났는데 아직 그 거리 안). 이미 싸우는 중이면 좀비가 그 거리 안에 있는 동안 계속 몰린 것이다.
- 위협 감지 단계(§17.6)는 도망을 시작할 수 없는 NPC(도망 중, 도망 대기 중)도 살피고, 좀비가 그 거리 안이면 결정을 요청한다.
- 행동: `fight_windup_sec`(0.4초) 뒤 첫 공격, 그 뒤 무기의 재사용 시간마다 한 번. 닿는 거리 안에 살아 있는 좀비가 없으면 끝난다(그다음 결정에서 좀비가 보이면 다시 도망을 시도한다).
- 공격 한 번(`NpcFighting.swing`)은 플레이어의 근접 규칙(`scripts/domain/combat/`)을 쓴다: 들고 있는 것 중 기본 피해가 가장 큰 무기(없으면 맨손 `unarmed`), 피해 = 무기 기본 피해 × 균등(`damage_roll_min`~`max`), `ZombieService.apply_damage_to_zombie(좀비, 피해, NPC id)`, 맞으면 무기 내구 1 감소(0이면 부서져 사라짐), 소음.
- 플레이어와 다른 점: 굴림은 NPC 자신의 저장되는 난수에서 뽑는다(전투 시스템의 난수는 플레이어 것). 스태미나와 팔 부상 보정이 없다. 닿는 거리는 무기 사거리와 `fight_range_m` 중 큰 쪽이다(NPC는 점이고 좀비에게 다가가지 않는데 좀비는 자기 공격 거리 1.5m에서 멈춘다. 사거리 1.3m인 칼로는 영영 못 때린다).
- NPC는 플레이어도 다른 NPC도 때리지 않는다(F-32).
- 전투 이벤트(`melee_attack`)는 만들지 않는다. 클라이언트는 좀비의 피해·죽음 이벤트로만 안다.

**그 밖의 행동 변화**

- 마시기: 혼자 사는 NPC가 집에서 `drink_carried_beyond_m`(15m)보다 멀리 있고 음료를 들고 있으면, 집 물 자리로 가지 않고 그 자리에서 들고 있는 것을 마신다.
- 먹기는 그대로다(들고 있는 음식 먼저, 없으면 집 보관함).

**저장·재시작·셀 내리기** (프로토콜 변경 없음, `PROTOCOL_VERSION` 그대로)

- NPC 문서의 구성 요소 `scavenge`(스키마 1): `{phase: "" | "to_container" | "searching" | "to_home" | "stowing", building_id, container_index, taken_units, left_useful, visited: [{building_id, result: "empty" | "left" | "blocked", day}], home_food_units, home_medical_units}`. 정수와 이름뿐이다. 기본값인 키는 쓰지 않는다: 수색한 적 없는 NPC의 문서는 스키마 번호뿐이라, 혼자 살지 않는 NPC는 저장 비용이 늘지 않는다. 이 구성 요소가 없는 옛 NPC 문서는 빈 것으로 읽는다.
- 수색 중인 NPC의 나머지는 기존 구성 요소에 있다: 행동과 타이머는 `behaviour`, 걷는 길은 `executor`, 고른 행동은 `decision`, 들고 있는 것은 `behaviour`의 인벤토리, 위험 기억은 `memories`. 그래서 수색 도중 저장 → 재시작, 수색 도중 셀이 내려갔다 올라옴 둘 다 같은 건물로 가던 길을 이어 간다(D11).
- 싸움·치료의 타이머도 `behaviour.timer_usec`다. 공격 대상은 저장하지 않는다(공격할 때마다 닿는 거리 안의 가장 가까운 좀비를 고른다).
- 행동 세기(`behaviour.counts`)에 `scavenge`·`treat`·`fight`·`fight_hit`·`fight_kill`이 생긴다.
- 화면 라벨은 늘리지 않았다: 수색은 걷기(`walk`)와 서 있기(`idle`), 치료는 `idle`, 싸움은 `flee`로 보인다(F29-010).

**먼 NPC**: 기존 규칙 그대로다(D4, F28-012). 셀이 시뮬레이션되지 않는 NPC는 멈춰 있고, 플레이어가 없는 동안 수색도 굶주림도 없다. 수색 가던 NPC가 시뮬레이션되지 않는 셀로 걸어 들어가면 거기서 멈췄다가 그 셀이 다시 돌 때 이어 간다.

**조립** (`ServerComposition`): `npc_behaviour`와 `npc_scavenge`가 둘 다 있을 때 구성 요소 `scavenge`를 등록하고, `NpcSurvivalSense`를 만들어 `NpcBehaviours.enable_survival`과 `NpcUtilityDecider.set_survival`에 준다. `npc_health`가 있으면 `npc_damaged`를 위험 기억에 잇고 자동 자가 치료를 끈다.

**다른 시스템에 더한 것**: `NpcHomes.building_center`·`container_position`, `NpcService.is_seeded_home`, `NpcBehaviourState.capacity`, `NpcHealth.self_treat_by_action`. 좀비·전투·보관함·생성 맵 코드는 고치지 않았다.

### 17.15 거처 옮기기(F-30, 구성 요소 `relocation`, 행동 `relocate`)

코드: `scripts/domain/npc/relocation/`(`NpcRelocation`, `NpcRelocationState`, `NpcRelocationPicker`, `NpcRelocationSettings`), 설정 `data/tuning/npc_relocation_settings.tres`, 행동 `resources/definitions/npc_actions/relocate.tres`. 임시 가정과 측정은 docs/15 §26, 작업 메모는 notes/f30-npc-relocation.md. 사용자 지시(2026-11-23): "npc는 자유의지가 있으며 생존을 최우선 시 함", "거처를 바꿔다닐 수도 있음".

혼자 사는 NPC(§17.13)가 **스스로 정해서** 다른 생성 건물로 이사한다. `CompositionConfig.npc_relocation`이 null이면 아무도 이사하지 않는다(F-29까지의 모습). `npc_scavenge`(§17.14)가 있어야 켤 수 있다. 이사에는 난수를 쓰지 않는다.

**언제** (`NpcRelocation.move_reason`, 급한 이유부터)

| 이유 | 조건 | 성격 |
|---|---|---|
| `attacked` | 집에서 공격받았다는 표시(`NpcRelocationState.attacked`)가 있다. 표시는 F-32가 `NpcRelocation.note_attacked()`로 세운다. 지금은 세우는 곳이 없다(연결 자리만 있다) | — |
| `hurt` | 체력이 최대의 `hurt_health_fraction`(0.5) 이하이고, 집 한가운데 `hurt_at_home_radius_m`(15m) 안에서 좀비에게 맞은 기억(`hurt_by_zombie`)이 강도 `hurt_memory_min_strength`(0.5) 이상으로 남아 있다 | 한도 × (1.5 − 용기): 용감하면 0.25, 겁이 많으면 0.75 |
| `danger` | 집 한가운데의 위험(§17.14 위험 기억의 합)이 `home_danger_threshold`(1.2) 이상. 방금 본 좀비 한 번은 0.5라서 한 번으로는 누구도 떠나지 않는다 | 한도 × 2^(위험 감수 + 용기 − 신경증 − 0.5), 0.5배~2배 |
| `no_supplies` | 자기 집을 뒤졌고, 최근 수색이 `exhausted_tries`(2)번 연속으로 "갈 건물 없음"이었고(주변 셀을 모두 들여다볼 수 있었는데 전부 비웠거나·막혔거나·위험하거나·남의 집), 음식(든 것 + 집)이 `move_when_food_at_most`(3)단위 이하 | 한도 × (1.5 − 위험 감수): 조심스러우면 5단위, 대담하면 2단위에서 떠난다 |

- `danger`와 `no_supplies`는 이사 들어온 날부터 `min_days_between_moves`(달력 1일) 동안은 이유가 되지 않는다. 다만 음식이 0이면 `no_supplies`는 바로 이유가 된다. `hurt`·`attacked`는 기다리지 않는다.
- 물은 집에서 마르지 않으므로(F28-006) 목마름만으로는 이사하지 않는다.
- 그 밖의 이유는 없다. 심심해서 옮기지 않는다.
- "갈 건물 없음"은 `NpcScavengeState.no_target_streak`으로 센다: 수색이 `no_target`으로 실패할 때, 반경 안의 셀을 모두 볼 수 있었던 경우에만 1 늘고(시뮬레이션되지 않거나 덜 지어진 셀이 있었으면 그대로), 수색이 시작되면 0이 된다.

**결정 계층** (§17.6)

- 행동 `relocate`: 기본 점수 0.74. 치료(1.0)와 위험 단계의 먹기·마시기(0.75~)보다 낮고 수색의 최대(0.73)보다 높다. 생존 순서는 도망 → (몰리면) 싸움 → 치료 → 위험 단계의 먹기·마시기 → **이사** → 수색 → 배회.
- 후보 조건 `requires_move_reason`: 이사 중이거나 위의 이유가 있는 NPC만(아니면 거절 `no_move_reason`). 갈 곳을 못 찾은 NPC는 `retry_choice_after_world_sec`(달력 6시간) 동안 후보가 아니다.
- "끝까지 가는 행동"(`runs_until_done`)이다. 좀비가 보이면 도망이 끊고, 다른 욕구가 위험 단계가 되거나 치료할 수 있게 되면 그것이 끊는다. 끊겨도 이사는 구성 요소에 남아 있어서, 다음에 `relocate`가 다시 시작되면 **하던 단계부터** 이어 간다.
- 이사 중에는 옛 집으로 돌려보낼 행동이 후보가 아니다(`blocked_while_moving`: 수색·배회, 거절 `moving`). 쉬기·잠은 침대로 가지 않고 서 있는 자리에서 한다. 도망은 옛 집으로 뛰지 않고 위협 반대쪽으로 뛴다.
- 새 행동이라 난수를 뽑지 않는다(`draws_jitter = false`, §17.14와 같은 이유).

**이사 한 번** (`NpcRelocationState.phase`)

1. `choosing` 고르기: 선 채로 기다리는 동안, 집 한가운데에서 `max_distance_m`(300m) 안의 셀(약 140개)의 건물 목록이 만들어진다(생성기 계획에서. **셀을 올리지 않는다**). 한 틱은 아직 목록이 없는 셀을 `scan_cells_per_tick`(1)개까지 만들거나(고르는 NPC 전부를 합쳐서. 이미 있는 셀은 그냥 지나간다), 셀이 다 준비된 NPC **한 명**이 고르게 한다(아래 "어디로"). 둘을 한 틱에 하지 않는다. 혼자 고르는 NPC는 약 140틱(60Hz에서 2.3초)이 걸린다. 고른 건물은 그 자리에서 **예약**한다(`NpcService.claim_home`). 후보가 없으면 이사는 끝나고(실패 `no_destination`) 6시간 뒤 다시 본다.
2. `packing` 짐 싸기: 집 보관함(메모리에 있는 것)을 차례로 가서 `pack_duration_sec`(4초)씩 서 있다가 꺼낸다. 순서는 음식 → 음료 → 치료제 → 지금 든 것보다 좋은 무기(든 것은 두고 간다). 인벤토리 칸(4)이 차면 더 못 꺼낸다. 그 밖의 물건은 두고 간다. 보관함으로 가는 길을 못 찾으면 그냥 떠난다.
3. `travelling` 가는 길: 새 집의 집 타일까지 `leg_length_m`(40m) 이하의 **구간**으로 나눠 걷는다(구간마다 길찾기 한 번, 길찾기 반경 60m의 0.8배 이하여야 한다: 설정 검사). 구간의 끝은 목적지 쪽 직선 위의 타일이고, 남은 거리가 40m 이하면 목적지다. 걷기·문은 실행 계층(§17.7) 그대로다.
   - 구간은 그 직선이 지나는 셀이 **모두 메모리에 있고 다 지어졌을 때만** 시작한다. 아니면 행동이 `not_ready`로 실패하고 재시도 대기(10초부터 두 배, 최대 120초) 뒤 다시 본다. NPC는 셀을 올리지도 짓지도 않는다.
   - 시뮬레이션되지 않는 셀로 걸어 들어가면 다른 NPC처럼 거기서 멈추고(D4), 그 셀이 다시 돌 때 이어 간다.
   - 구간의 길을 못 찾으면 `leg_retry_pause_sec`(1초) 뒤 옆으로(±35°, ±70°, ±110°, 길이 0.6배) 다시 건다. `max_leg_failures`(5)번 연속 실패하면 목적지를 **포기**한다: 그 건물을 `blocked`로 기억하고(수색의 방문 기록), 예약을 풀고, **서 있는 자리에서 다시 고른다**. 이때는 옛 집도 후보다(다른 후보가 없으면 옛 집으로 돌아간다).
   - 이사를 시작한 지 달력 `give_up_days`(2일)가 지나도 도착하지 못했으면 같은 방식으로 포기하고 다시 고른다.
4. `settling` 들어가기: 집 타일에서 `settle_duration_sec`(5초) 뒤 그 건물이 집이 된다. 구성 요소 `home`이 새 건물과 집 타일을 가리키고, `NpcService.settle_home`이 명단 기록을 바꾼다. 새 집 보관함을 뒤진 것으로 만들고(`ContainerService.search_now`: 루팅은 플레이어가 처음 열 때와 같은 시드), 들고 온 음식·음료·남는 무기를 넣는다(수색의 "집에 넣기"와 같다). 치료제와 가장 좋은 무기는 지닌다. 침대·물·음식 자리는 새 건물에서 계산된다(§17.13).

이사한 뒤에는 수색(§17.14)이 새 집 기준으로 돈다. 옛 동네에서 비운 건물의 기억은 남는다.

**어디로** (`NpcRelocationPicker.choose`, 순수 함수)

- 후보: NPC가 살 수 있는 생성 건물(`NpcHomePicker.is_home`: 집 타일·침대·물 자리·보관함) 중
  - 자기 집이 아니고, **잡히지 않은 것**(다른 NPC의 집, 다른 NPC가 이사 가는 중인 건물: `NpcService.taken_home_ids`),
  - `empty`로 기억하지 않고, `blocked`로 기억한 지 `blocked_forget_days`가 지난 것,
  - 건물 한가운데의 위험이 수색의 위험 한도(§17.14) 미만인 것,
  - 집 한가운데에서 `min_distance_m`(30m)~`max_distance_m`(300m). 위험을 피해 떠날 때(`danger`·`hurt`·`attacked`)는 `danger_min_distance_m`(80m)부터.
- 비용(m)이 가장 작은 것, 같으면 건물 id가 작은 쪽:
  거리(집 한가운데에서. 포기하고 다시 고를 때는 서 있는 자리에서) + 위험 × `danger_cost_m`(60) + 집이 아니면 `other_type_cost_m`(40) − `prospect_bonus_m`(12) × 주변에 뒤질 만한 건물 수(그 건물의 셀과 둘레 8셀에서, 잡히지 않았고 비웠다고 기억하지 않는 보관함 있는 건물. 자기는 빼고 최대 `prospect_cap` 8).
- 닿을 수 있는지는 미리 알 수 없다(수백 m 길찾기를 하지 않는다). 가다가 못 가면 위의 "포기"가 처리한다.
- 고른 결과는 캐시 상태·계획 순서와 무관하다. 고르는 데 걸리는 틱 수는 캐시 상태에 따라 다르다(재시작한 서버는 목록을 다시 만든다).

**누가 어디 사는가** (`NpcService`)

- 예약 `home_claims: {building_id: npc_id}`: 이사 가는 중인 건물. **월드 문서에 저장**한다(NPC의 셀이 메모리에 없는 동안에도 그 건물이 잡혀 있어야 한다). 명단에 없는 NPC는 사는 집도 이것으로 잡는다.
- `is_seeded_home(building_id)`: 명단 기록의 집이거나 예약된 건물이면 참. 수색(§17.14)과 이사 후보가 이것으로 "남의 건물"을 뺀다. 그래서 **두 NPC가 같은 건물을 잡지 않는다**.
- `claim_home(npc_id, building_id)`(이미 잡힌 건물이면 거절), `release_home_claim`, `settle_home(npc_id, building_id)`: 명단 NPC면 명단 기록 `homes[definition_id]`를 새 건물로 바꾸고 예약을 푼다. 옛 집은 그 순간 비어서 다른 NPC가 수색하거나 이사 올 수 있다.
- 명단 기록이 새 집을 가리키므로 처음 배치(`_choose_homes`)와 옛 월드 한 번 옮기기(`_relocation_target`, §17.13)는 이 NPC를 다시 건드리지 않는다.
- 깨어날 때 맞춤(`NpcRelocation.on_npc_woke`): 명단 기록·예약은 월드 문서에, NPC의 집·이사 상태는 셀 문서에 있어서 저장 사이에 죽은 서버는 둘이 어긋날 수 있다. NPC가 깨어날 때 **NPC 문서를 기준으로** 맞춘다: 집이 기록과 다르면 기록을 고치고, 이사 중인데 예약이 없으면 다시 잡고, 그 건물을 남이 잡았으면 다시 고른다.
- 죽은 NPC: 이사 중이었으면 예약을 풀고 이사를 지운다(`NpcHealth.npc_died`). 든 것은 죽은 자리에 떨어진다(F-25 그대로: 길 위). 옛 집은 기록에 남는다(F-28과 같다). 월드에서 지워진 NPC는 예약을 모두 잃는다.

**저장·재시작·셀 내리기** (프로토콜 변경 없음, `PROTOCOL_VERSION` 그대로, 스키마 번호 그대로)

- NPC 문서의 구성 요소 `relocation`(스키마 1): `{phase: "" | "choosing" | "packing" | "travelling" | "settling", reason, target_building_id, target_tile: [x, z], scan_index, container_index, packed, packed_units, leg_failures, started_day, from_here, attacked, last_settled_day, moves, no_choice_until_world_sec}`. 정수·이름·참거짓뿐이다. 기본값인 키는 쓰지 않는다: 이사한 적 없는 NPC의 문서는 스키마 번호뿐이다. 이 구성 요소가 없는 옛 NPC 문서는 빈 것으로 읽는다.
- 구성 요소 `scavenge`에 `no_target_streak`(0이면 쓰지 않음)이 늘었다. 스키마 1 그대로, 없는 저장은 0.
- 월드 문서 `systems.npc.home_claims`(비어 있으면 쓰지 않음). 없는 저장은 빈 것. 명단 기록 `homes`의 값이 이사로 바뀐다(형식은 그대로).
- 나머지는 기존 구성 요소: 행동과 타이머는 `behaviour`, 걷는 길은 `executor`, 든 짐은 `behaviour`의 인벤토리. 그래서 이사 도중 저장 → 재시작, 이사 도중 셀이 내려갔다 올라옴 둘 다 **같은 건물로 가던 길을 이어 간다**(D11). 무엇이 비트까지 같은지는 docs/15 §26.2.
- 행동 세기(`behaviour.counts`)에 `relocate`가 생긴다. 화면 라벨은 늘리지 않았다: 이사 중인 NPC는 `walk`로 보인다(F30-010).

**먼 NPC**: 기존 규칙 그대로다(D4, F28-012). 플레이어가 근처에 없으면 이유도 생기지 않고 이사도 멈춰 있다.

**비용**: 고르는 동안 틱마다 셀 하나의 목록(0.1~1ms) 또는 고르기 한 번(건물 400채에 약 1.5ms), 짐 싸기 0.2ms, 구간 시작 0.06ms + 길찾기 한 번, 입주 0.4~0.9ms. 이사하지 않는 NPC는 결정 때 `move_reason` 한 번(기억 64개 이하를 훑는다)뿐이다. docs/15 §26.1.

**조립** (`ServerComposition`): `npc_behaviour`·`npc_scavenge`·`npc_relocation`이 모두 있을 때 구성 요소 `relocation`을 등록하고, `NpcBehaviours.enable_relocation`이 `NpcRelocation`을 만들어 `NpcUtilityDecider.set_relocation`에 준다. `npc_health`가 있으면 `npc_died`를 잇는다.

**다른 시스템에 더한 것**: `NpcService`(예약과 `settle_home`, `taken_home_ids`; `is_seeded_home`의 뜻이 "잡힌 건물"로 넓어짐), `NpcScavenging`(셀 목록 공개 `cells_around`·`buildings_of`(살 수 있는지 포함), 캐시 256 → 1024셀, `no_target_streak`, 짐 옮기기 공개 함수), `NpcSurvivalSense`(`danger_sources`, `remembers_hurt_near`), `NpcActionDefinition`(`requires_move_reason`, `blocked_while_moving`), `NpcUtilityDecider`(두 거절 코드), `NpcBehaviours`(행동 `relocate`, 이사 중 쉬기·도망). 좀비·전투·보관함·생성 맵·길찾기·네트워크 코드는 고치지 않았다.

**테스트** `tests/unit/npc_relocation_test.gd`: 설정·구성 요소·고르기(손으로 만든 목록), 예약과 명단 기록, 이유와 성격 한도, 시골 NPC가 먹을 것이 떨어져 이사하고 거기서 사는 장면, 좀비를 거듭 본 집을 떠나는 장면, 두 NPC가 같은 건물을 잡지 않음, 이사 도중 저장 → 재시작, 셀 내리기, 좀비를 만나 도망쳤다가 이어 가기, 길 위에서 죽음, 길 없는 목적지 포기, 갈 곳 없음, 측정(고르기, 10·25명).

### 17.16 발견과 대화(F-31, 단계 `social`, 구성 요소 `social`, 행동 `meet`, NetModule `NpcDialogueNet`)

코드: `scripts/domain/npc/social/`(`NpcSocial`, `NpcDialogue`, `NpcReactionRules`, `NpcSocialState`, `NpcSocialSettings`, `NpcDialogueLines`), 네트워크 `scripts/services/multiplayer/npc_dialogue_net_module.gd`·`client_dialogue_state.gd`·`npc_dialogue_net_settings.gd`, 화면 `scripts/presentation/npc_talk_intent_policy.gd`·`npc_talk_presentation_formatter.gd`. 설정 `data/tuning/npc_social_settings.tres`·`npc_dialogue_net_settings.tres`, 대사 `resources/definitions/npc_dialogue/lines_ko.tres`, 행동 `resources/definitions/npc_actions/meet.tres`. 임시 가정과 측정은 docs/15 §27, 작업 메모는 notes/f31-npc-dialogue.md. 사용자 지시(2026-11-23): "유저가 발견했을 때 포섭을 할 지 죽일지는 유저 선택, 역으로 성격이 포악하거나 대화에서 트러블이 생길 시 유저를 공격할 수 있음", "npc는 자유의지가 있으며 생존을 최우선 시 함".

NPC가 플레이어를 **보고, 반응하고, 말을 받는다.** `CompositionConfig.npc_social`이 null이면 NPC는 플레이어를 모른 척하고 아무도 말을 걸 수 없다(F-30까지의 모습). 게임 안에 LLM·외부 API는 없다: 대화는 정해진 선택지이고, NPC의 대답은 계산한 결과이며, 문장은 데이터 파일에서 고른다. 이 티켓의 어느 규칙도 난수를 뽑지 않는다.

**범위 밖(F-32)**: 포섭 수락, NPC가 플레이어를 공격하는 것, 포섭된 NPC의 생활. 이 절은 그 티켓이 이을 자리 둘을 남긴다(아래 "F-32가 이을 자리").

**발견.** 단계 `social`(행동 단계 뒤, 체력 단계 앞)이 `notice_check_period_sec`(0.5초)마다 깨어 있는 NPC를 묶음 열로 나눠 본다(위협 감지와 같은 방식: 저장된 스케줄러 시계에서 차례를 구하므로 자기 상태가 없다). 잠든 NPC는 보지 않는다. 보는 규칙은 좀비를 볼 때와 같다: `NpcDecisionSettings.threat_sight_range_m`(15m) 안, 방향 무관, `ServerWorld.is_line_blocked`로 가려지지 않음. 온라인이고 캐릭터가 있고 살아 있는 플레이어만 본다.

**반응**(`NpcReactionRules`, 순수 함수). 보이는 플레이어마다:
- 위협 = 낯선 사람 기본값 + 무기를 지님 + 이 NPC를 다치게 한 횟수 + NPC를 죽이는 것을 본 횟수(기억) + 관계의 두려움·원한 − 신뢰·호감. 0~1.
- 두려움 = 위협 × (`fear_base` − 배짱). 배짱은 용기·위험 감수·차분함(1 − 신경성)이고, 다쳤거나 이미 겁먹은 NPC는 배짱이 줄어든다.
- 따뜻함 = 외향성·친화성·신뢰·호감.
- 두려움 ≥ `flee_fear` → `afraid`(도망), ≥ `hide_fear` → `hide`(거리 둠), 따뜻함 − 위협 ≥ `greet_warmth` → `greet`(다가와 인사), 그 밖 → `wary`(서서 지켜봄).

NPC마다 **공개 반응 하나**가 있다(`NpcSocialState.reaction`: `none`·`wary`·`hide`·`greet`·`afraid`·`talk`). 보이는 플레이어 중 가장 두려운 상대에 대한 반응이고, 대화 중이면 `talk`다. 누구에 대한 반응인지와 점수는 서버 밖으로 나가지 않는다. 이 값은 저장하지 않는다.

**몸의 반응**은 결정 계층이 정한다. `NpcUtilityDecider`의 하드 인터럽트 단계가 좀비 다음으로 `NpcSocial.directive()`를 묻는다(좀비가 항상 먼저다).
- `afraid`: 그 플레이어를 위협으로 삼아 기존 `flee` 행동. 보이는 동안 계속(기록 `player_feared`).
- 대화 중: 새 행동 `meet`(선택 불가·난수 없음, 싸움처럼 인터럽트로만 시작), 방식 `talk`: 서서 플레이어를 본다.
- 플레이어를 **새로 알아챈 뒤 `attention_sec`(8초) 동안만**(시야에서 `renotice_after_sec` 60초 이상 벗어났다 돌아오면 다시): `hide` → `meet`/`back_off`(10m 안이면 8m 물러남), `greet` → `meet`/`approach`(2.5m까지 걸어옴), `wary` → `meet`/`watch`(기록 `player_met`). 그 뒤에는 하던 생활로 돌아간다(라벨은 보이는 동안 남는다).
- 길이 없어 걷지 못하면 실패가 아니라 그 자리에 선다. 요구가 사라졌는데 `meet`가 돌고 있으면 멈춘다.
- 단계 `social`은 아무것도 정하지 않는다: `directive()`의 답이 바뀌면 스케줄러에 결정을 요청할 뿐이다(`player_noticed`). 서 있는 NPC를 플레이어 쪽으로 돌리는 것만 직접 한다.
- 끝까지 가는 행동(수색·이사·잠)도 이 인터럽트에 끊긴다. 이사는 이어 가고, 수색은 그 나들이를 버린다(좀비를 봤을 때와 같다).

**플레이어가 NPC를 때리면**(`NpcHealth.npc_damaged`, 출처가 플레이어 id): 기록의 `harmed` +1, 관계(두려움 +, 신뢰 −, 원한 +), 감정(공포·분노), 기억 `attacked_by_player`, 진행 중인 대화 종료(`npc_hurt`), 즉시 다시 봄. NPC는 여기서 반격하지 않는다(F-32).

**대화**(`NpcDialogue`, 서버만). 플레이어 하나와 NPC 하나 사이, NPC는 한 번에 한 명과만. 요청 셋: `start`·`choose`·`end`. 실패는 요청 자체를 볼 수 없었다는 뜻이고(`unknown_npc`·`npc_dead`·`npc_unavailable`·`too_far`(3m)·`no_line_of_sight`·`npc_talking`·`npc_busy`(도망·싸움 중)·`not_talking`·`stale_turn`·`bad_choice`, 그리고 `player_dead` 같은 플레이어 행동 차단 사유), 성공은 **화면**을 돌려준다: `{npc_id, npc_name, open, turn, line, choices: [[choice_id, text], ...], end_reason}`. `turn`은 화면 번호이고, 선택은 자기가 답하는 화면 번호를 같이 보낸다(옛 화면에 대한 선택은 `stale_turn`).

NPC가 **말하기를 거부**하면 성공이되 `open` false다(`end_reason` `refused`, `line`이 거절하는 말): 두려움 ≥ `refuse_fear`, 원한 ≥ `refuse_resentment`, 방금 거절했거나 NPC가 먼저 끝낸 뒤 `refuse_cooldown_sec`(20초) 안.

| 마디 | 선택지 | 하는 일 |
|---|---|---|
| `asleep`(자는 NPC) | `wake`, `leave` | 깨우면 신뢰 −, 분노 +. 두려움 ≥ `wake_startle_fear`면 놀라 깨서 대화 없이 끝(틀어진 대화 `woken`), 아니면 투덜대며 `root`로. 조용히 물러나면 아무 일 없음. 서 있기만 해서는 깨지 않는다 |
| `root` | `greet`(대화당 한 번), `who`, `give`, `news`, `trade`, `join`, `threaten`, `leave` | 아래 |
| `give` | `give:<n>`, `back` | 플레이어가 가진 음식·음료·치료제 목록(종류별 첫 묶음, 5개까지) |
| `trade` | `trade:<n>`, `back` | NPC가 받아들일 1대1 교환 목록(4개까지) |

- `greet`: 하루 한 번만 신뢰·호감 +. 말투는 따뜻함·중립·차가움 셋.
- `who`: 신뢰가 낮으면 안 알려 줌, 외향적이면 길게, 아니면 이름만.
- `give:<n>`: **실제로 1단위가 플레이어 인벤토리에서 NPC 인벤토리로 옮겨진다**(`InventoryService.transfer_item`). NPC 가방이 꽉 차면 거절(아무것도 안 바뀜), 너무 무서우면 안 받음. 신뢰·호감 +, 두려움 −, 의존 +. 필요한 것(배고플 때 음식, 목마를 때 음료, 다쳤을 때 치료제)이면 최대 2배, 같은 날 같은 플레이어의 선물은 받을 때마다 절반.
- `news`: 신뢰 ≥ `news_min_trust`일 때 NPC가 **기억하는 것**을 말한다: 가장 강한 위험 기억의 자리, 그다음 자기가 비운 가장 가까운 건물(방향 8방위·거리 10m 단위; −Z가 북, +X가 동). 한 대화에서 같은 것을 두 번 말하지 않는다.
- `trade:<n>`: 1단위와 1단위를 한 거래로 바꾼다(`InventoryService.exchange_items`, 전부 아니면 전무). NPC는 종류별 값(음식 2, 음료 2, 치료제 4, 무기 5, 그 밖 1; 필요한 것은 1.5배)으로 따져 받는 쪽이 주는 쪽 × (1 + 욕심 − 신뢰 할인) 이상일 때만 내놓고, 마지막 음식·음료 1단위와 하나뿐인 무기는 내놓지 않는다. 성사되면 신뢰 +.
- `join`: **요청을 적어 두기만 한다**(기록 `join_requests`·`join_last_at`·`join_last_lean`, 신호 `join_requested`). NPC는 기울기(`NpcReactionRules.join_lean`: 성격 60%, 관계 40%, FD-10)에 따라 "생각해 볼게요/아직은/됐어요" 중 하나를 말할 뿐, 관계·거처·행동은 바뀌지 않는다.
- `threaten`: 두려움 +(소심할수록 크게), 신뢰 −, 원한 +(대담할수록 크게). 배짱 ≥ `defiant_boldness`면 맞받아치고 아니면 겁먹는다. 대화는 끝나고 틀어진 대화 `threatened`로 적힌다.
- `leave`: 작별 인사와 함께 끝.
- 한 대화의 선택 수가 한도(12 + 외향성 × 8)를 넘으면 NPC가 끝낸다.

**서버가 끝내는 경우**(매 틱 확인, 플레이어에게 알림): 5m 넘게 멀어짐 `too_far`, 60초 동안 선택 없음 `timeout`, NPC가 도망·싸움 `npc_busy`, 다침 `npc_hurt`, 죽거나 메모리에서 나감 `npc_gone`, 플레이어가 나가거나 죽음·잠 `player_gone`·`player_unable`.

**대사**(`NpcDialogueLines`): 상황 열쇠 → 문장 몇 개. 어느 변형을 말할지는 NPC마다 세는 번호(`line_counter`, 저장됨)로 돌려 가며 고른다. 빈 열쇠는 빈 문장이고 한 번 경고한다(대화는 깨지지 않는다). `{name}`·`{item}`·`{dir}`·`{dist}`·`{give}`·`{take}`만 채운다.

**저장.**
- 구성 요소 `social`(스키마 1): 플레이어별 기록(처음 말을 걸었거나 때린 때, 대화·거절·조름 횟수, 틀어진 대화 횟수·마지막 이유·때, 선물(날·그날 수·총수), 인사한 날, 다치게 한 횟수·때, 동행 요청 횟수·때·기울기, 깨운 횟수)과 `line_counter`. 기록은 플레이어가 말을 걸거나 때릴 때 생긴다(보이기만 해서는 NPC 문서가 바뀌지 않는다). 플레이어 32명까지(가장 오래 대화하지 않은 기록부터 잊는다).
- 점수(신뢰·두려움·호감·원한·의존)는 기존 `relationships` 구성 요소의 NPC → 플레이어 기록에 그대로 둔다. 처음 점수가 바뀔 때 기록이 생기고, 낯선 사람의 처음 신뢰는 0.15 + 0.2 × 친화성이다. 보이기만 해서는 관계 기록이 생기지 않는다.
- 단계 `social`의 월드 문서: 지금 누가 누구를 보고 있는지(마지막으로 본 시각, 관심이 끝나는 시각, 반응)와 마지막으로 요구한 것. 그래서 **재시작한 서버는 계속 돈 서버와 같은 결정을 한다**(재시작 때문에 "새로 알아채는" 일이 없다; `phase4_acceptance_test`·`npc_behaviour_day_test`의 재시작 비교가 사회 계층을 켠 채 통과한다).
- **대화는 저장하지 않는다.** 재시작하면 대화는 없고(클라이언트 거울도 접속 때 비운다), 그때까지 바뀐 관계·기록·물건은 남는다.
- 기존 저장: 구성 요소가 없는 NPC는 빈 기록으로 시작한다. 세이브 스키마 번호는 그대로다.

**네트워크**(`PROTOCOL_VERSION` 20 → 21).
- NPC 공개 행(접속 조각·`npc_entered`)에 9번째 값 `PUBLIC_REACTION`(`NpcNetProtocol.REACTIONS`의 번호)이 붙고, 바뀌면 신뢰 채널 0의 이벤트 `npc_reaction_changed {event_type, npc_id, world_time, reaction}`가 간다. 조건(F-25)과 같은 방식이고, 라벨 말고는 아무것도 나가지 않는다.
- `NpcDialogueNet`(전부 reliable, 채널 0):

| 방향 | RPC |
|---|---|
| 클라이언트 → 서버 | `_rpc_request_talk(request_id, npc_id)` |
| 클라이언트 → 서버 | `_rpc_request_choose(request_id, npc_id, turn, choice_id)` |
| 클라이언트 → 서버 | `_rpc_request_end(request_id)` |
| 서버 → 말하는 사람 | `_rpc_dialogue_result(request_id, ok, reason, view)` |
| 서버 → 말하는 사람 | `_rpc_dialogue_ended(view)`(서버가 끝낸 대화) |

- 행위자는 항상 보낸 피어의 플레이어다. 서버 검사 순서: `not_joined` → `bad_type` → `bad_sequence` → `bad_npc_id`·`bad_turn`·`bad_choice_id` → `rate_limited`(세 요청이 한 통, 초당 4·몰아서 6) → `dialogue_unavailable` → `unknown_npc`(그 피어에게 알려 준 NPC가 아님: 관심 밖의 NPC가 있는지 새지 않는다) → `NpcDialogue`의 사유 그대로.
- **대사와 선택지는 말하는 사람에게만 간다.** 다른 사람은 그 NPC의 반응이 `talk`로 바뀐 것만 본다.
- 선물·거래의 인벤토리 변화는 기존 `InventoryNet`이 주인에게 보내고, 요청이 성공할 때마다 `flush_pending_save`로 저장을 건다(거래 모듈과 같은 호출).

**클라이언트**(자리 표시 수준, 실제 게임 창에서 본 적 없음): Enter로 3m 안 가장 가까운 살아 있는 NPC에게 말 걸기, 화면 아래 가운데의 대화 패널(이름·대사·번호 붙은 선택지), 숫자 1~9로 선택, Esc로 끝내기, 끝난 뒤 4초 동안 마지막 말과 이유 표시. NPC 이름표 뒤에 반응 꼬리표(`[경계]`·`[거리 둠]`·`[인사]`·`[겁먹음]`·`[대화 중]`).

**F-32가 이을 자리.**
1. **대화가 틀어짐**: `NpcDialogue.conversation_went_badly(npc_id, player_id, reason)`(이유 `threatened`·`woken`·`pestered`)와 저장되는 기록 `bad_talks`·`last_bad_reason`·`last_bad_at`. 적대 판정은 이것과 관계의 두려움·원한, 성격으로 하면 된다.
2. **동행 요청**: `NpcDialogue.join_requested(npc_id, player_id, lean)`와 기록 `join_requests`·`join_last_at`·`join_last_lean`. 수락 규칙은 F-32가 정한다(`NpcReactionRules.join_lean`은 대사를 고르는 데만 쓴다).
그 밖: `NpcSocial.npc_harmed_by_player`, `player_noticed`, `NpcDialogue.gift_given`·`trade_made`. 공격받은 NPC의 이사(`NpcRelocation.note_attacked`, §17.15)는 아직 잇지 않았다.

**비용.** 플레이어가 아무도 안 보이면 비교 몇 번이다. 측정은 docs/15 §27.1.

### 15.3.2 건물 종류·숲·강·다리(F-34, 생성기 버전 2)

사용자 지시(2026-11-25): "집 말고도 대형마트, 총포상, 경찰서, 소방서, 공장, 건축물 자재창고, 등등의 요소들도 있어야 해 맵 곳곳에 흩어져 있어야하고 숲, 강, 다리 등 도 있어야 하고". §15.3.1의 생성 맵에 더한다(이 절은 파일 끝에 붙였다: §15.3.1 다음에 읽는다). 수치와 세부 규칙은 전부 임시다(docs/15 F-34 절, F34-001~). 배치·평면은 새로 만든 것이고 다른 게임의 맵을 베끼지 않는다.

**바뀌지 않는 것**: 마을과 마을 사이 길의 자리(시드에 넣는 버전은 `LAYOUT_SEED_VERSION = 1`로 고정), 셀 = 블록, 셀 경계 = 길, 셀 단위 지연 배치, 건물 id(`gen_<x>_<z>_<n>`), 셀 기록 형식. `GENERATOR_VERSION`은 2다.

**자리를 따로 받는 건물(landmark)**: 원형(`ProceduralBuildingArchetype`)에 `placement`가 생겼다. `zone`(F-33: 구역 가중치로 필지에 뽑힘), `town_landmark`(마을마다 크기에 따라 정해진 수, 블록 하나를 차지), `roadside_landmark`(마을 사이 길가 셀에 확률로), `town_and_roadside`(둘 다). 마을 반지름이 `landmark_min_town_radius_m` 이상이면 1채, `landmark_extra_per_radius_m`마다 1채 더. 블록은 마을 안 깊이(`landmark_depth_min/max_permille`, 0 = 중심, 1000 = 가장자리)에 맞는 빈 블록에서 마을 시드로 고른다(없으면 아무 빈 블록). 강이 지나는 셀은 고르지 않는다. 길가는 길가 셀마다 주사위 한 번(`roadside_per_10000`의 합)이고 뽑히면 농가 대신 그 건물이 선다. 블록의 필지 격자는 `landmark_lot_grid`이고 남는 필지는 마을이면 상업 구역, 길가면 시골 구역 원형으로 채운다. 시작 마을(반지름 500m)은 모든 종류를 갖는다. 건물은 여전히 셀 하나 안에 선다(블록 안쪽 44 × 44타일에서 마당 2타일씩 뺀 40 × 40이 최대).

| 원형(= `building_type`) | 자리 | 크기(타일, 긴 변 × 짧은 변) | 평면 | 보관함 | 루팅 테이블 |
|---|---|---|---|---|---|
| `supermarket` 대형마트 | 마을 ≥ 190m, 250m마다 +1 | 26~36 × 18~26 | `market`: 진열대 줄이 있는 매장, 뒤쪽 창고 띠(문 2), 그 끝 사무실, 뒷문 | 14~20(사무실 2개는 `dev_store`) | `gen_supermarket` |
| `gun_store` 총포상 | 마을 ≥ 250m | 9~12 × 7~9 | `backroom`: 매장 + 뒷방 | 4~6(뒷방 2개는 `gen_armory`) | `gen_gun_store` |
| `police_station` 경찰서 | 마을 ≥ 190m | 16~22 × 12~16 | `corridor`: 가운데 복도, 양쪽 방마다 문 | 7~10(끝 방 3개는 `gen_armory`) | `gen_police` |
| `fire_station` 소방서 | 마을 ≥ 240m | 16~20 × 11~14 | `bays`: 앞면에 문 여럿인 차고 + 벽 뒤 숙소 두 칸 | 6~9 | `gen_fire_station` |
| `factory` 공장 | 마을 ≥ 300m 가장자리, 길가 1.5% | 28~38 × 18~28 | `hall_offices`: 기계 줄이 있는 큰 홀 + 한쪽 끝 사무실들, 하역 문 | 12~18(사무실 2개는 `melee_tools`) | `gen_factory` |
| `materials_warehouse` 건축 자재 창고 | 마을 ≥ 240m 가장자리, 길가 2.5% | 20~30 × 14~22 | `open_aisles`: 선반 줄이 있는 홀 하나, 하역 문 | 10~16 | `gen_materials` |
| `pharmacy` 약국 | 상업 구역 가중치 14 | 7~10 × 6~8 | `backroom` | 3~5(뒷방 1개는 `dev_clinic`) | `gen_pharmacy` |
| `gas_station` 주유소 | 마을 ≥ 120m 가장자리, 길가 4% | 8~11 × 6~8 | `backroom` | 3~5(뒷방 1개는 `melee_tools`) | `gen_gas_station` |
| `school` 학교 | 마을 ≥ 300m | 26~34 × 16~22 | `corridor` | 10~14 | `gen_school` |
| `church` 교회 | 마을 ≥ 150m, 300m마다 +1 | 14~18 × 8~10 | `backroom` | 2~4 | `gen_church` |
| `hospital` 병원 | 마을 ≥ 400m | 26~32 × 18~24 | `corridor` | 12~16 | `gen_hospital` |

F-33의 원형 12개(집·가게·진료소·창고·농가 등)는 그대로다(`since_version = 1`, 평면 `rooms`).

**평면(`ProceduralBuildingLayout`)**: 건물 자체의 좌표계(u = 긴 변, v = 짧은 변)에서 만들고, 첫 바깥문이 두 축 모두 낮은 쪽 절반에 오도록 뒤집는다. 그래서 "뒤"와 "끝"은 늘 그 문에서 먼 쪽이다. 모든 방은 바깥문에서 문만 지나 닿는다(테스트가 건물마다 걸어 본다). 바깥문이 더 있는 평면(뒷문·하역 문·차고 문)은 `ProceduralBuilding.extra_doors`에 적고, `pieces()`가 그 자리의 바깥벽 조각을 문 조각으로 바꾼다. 보관함은 진열대 줄이 있으면 줄 위에 고르게, 없으면 바깥벽을 따라 놓고, 원형의 `special_containers`개는 잠가 두는 방(뒷방·사무실·끝 방)에 `special_loot_table_id`로 놓는다(`MapContainerPlacement.loot_table_id`).

**총기 자리(F-17 연결)**: 총과 탄약은 아직 없고 새 아이템도 만들지 않았다. 경찰서 끝 방과 총포상 뒷방의 보관함은 루팅 테이블 `gen_armory`를 쓴다(지금은 진압봉·전기 진압봉·사냥칼·마체테·붕대). 루팅은 처음 수색할 때 굴리므로(§15.3), F-17이 `gen_armory`(와 `gen_gun_store`·`gen_police`)에 총·탄약 항목을 더하면 생성기를 고치지 않고도, 이미 만들어진 월드에서 아직 아무도 뒤지지 않은 보관함까지 그 물건이 나온다.

**강(`ProceduralRivers`)**: 강 하나는 맵 전체를 가로지르는 함수의 그래프다. z를 따라 흐르는 강은 가운데가 x = f(z), x를 따라 흐르는 강은 z = f(x)이고 f는 자리 + 사인 두 개(큰 굽이, 작은 굽이)다. 물은 줄마다 가운데에서 `river_half_width_tiles`(5: 폭 11타일) 안의 타일이고 다음 줄의 가운데까지 이어 붙여 끊기지 않는다. 강은 번갈아 한 축씩 놓는다(기본 2개: 하나씩). 강의 띠 전체가 시작 마을 예약 사각형과 맵 가장자리에서 `river_margin_m`(60m) 떨어지게 자리를 고르고, 그럴 수 없는 작은 맵에는 강이 없다. 강은 마을을 지나갈 수 있다(강에 닿는 건물은 빠진다: 발자국을 1타일 넓혀 물이나 다리에 닿으면 만들지 않는다).

- **다리**: 물 타일 가운데 (a) 길이 있는 셀 경계의 길 띠(양쪽 3타일)에 든 것(마을의 모든 셀 경계와 마을 사이 길), (b) 강을 따라 `footbridge_spacing_m`(400m)마다 `footbridge_width_tiles`(3)줄(징검다리: 길이 없는 곳에서도 건널 수 있게)은 다리다. 다른 강의 물이 겹친 징검다리 타일은 물이다.
- **막힘**: 물 타일과 물이 아닌 타일(땅·다리) 사이의 변은 지나갈 수 없다. 다리와 땅 사이, 다리끼리는 열려 있다. 강은 맵을 둘로 나누므로 두 자리가 같은 기슭인지는 f의 어느 쪽인지로 정확히 안다(`same_bank`).

**숲과 나무**: 숲은 원판(`forest_count` 18개 시도, 반지름 150~480m, 가운데가 예약 사각형이면 뺌)이고 셀마다 가장자리를 반지름의 ±20%만큼 들쭉날쭉하게 한다. 숲 셀(마을 밖)은 타일의 16%(가운데)~6%(가장자리)에 나무가 선다. 나무는 타일 하나를 차지하고 네 변이 모두 막힌다(지나갈 수 없고, 시야·직선 판정도 막는다: "부분적으로 가린다"는 나무 사이로는 보이고 나무 너머는 안 보인다는 뜻). 그 밖에 들판 셀에 0~3그루, 건물 없는 마을 블록의 40%는 공원(6~18그루), 건물 있는 블록에 0~3그루. 나무는 길 띠(길가·마을 셀의 모든 띠, 들판 셀은 길이 있는 경계의 띠), 강·다리, 건물과 그 둘레 2타일, 처음 놓는 좀비 자리에는 서지 않는다.

**땅은 엔티티가 아니다(`ProceduralCellTerrain`)**: `ProceduralMapGenerator.terrain_of(cell)`이 셀의 강 마스크(타일당 1바이트: 땅·물·다리), 나무 타일 목록, 바닥 종류(`GRASS`·`FOREST`·`FIELD`·`TOWN`), 길인 경계(`road_sides`)를 준다. 저장도 전송도 하지 않는다: 서버와 클라이언트가 같은 시드로 같은 것을 계산한다. `plan_cell`은 나무를 만들지 않는다(NPC가 수백 셀을 계획할 때 비용이 늘지 않게).

**이동·길찾기·시야**: `ProceduralMapService`가 셀이 메모리에 올라올 때(`LOADING → PRELOADED`) 그 셀의 막힌 변과 지을 수 없는 타일을 `BuildingService.set_static_blockers(cell_id, edge_keys, tile_keys)`로 넘기고, 셀이 내려갈 때 `clear_static_blockers(cell_id)`로 거둔다. 고정 막힘은 구조물의 막는 변과 **한 집합**에 들어가므로 이동 보정(`resolve_movement_step`: 멈춤·미끄러짐), `is_edge_blocked`를 쓰는 모든 길찾기(좀비, NPC 실행 계층), 직선 막힘(`is_line_blocked`: 좀비 시야·근접 공격·NPC 위협 감지)이 벽과 똑같이 본다. 경로 탐색 코드는 바꾸지 않았다. 변은 소유자(셀)별로 세어서 두 셀이 함께 가진 경계 변은 한 셀이 내려가도 남는다. 벽이 선 변의 고정 막힘을 거두거나 그 반대여도 남은 쪽이 계속 막는다.
- 배치: 물·나무 타일과 그 변, 고정 막힘 변에는 지을 수 없다(`blocked_by_terrain`, 검사 순서는 `slot_occupied` 다음). 생성 건물도 같은 규칙을 지나지만 생성기가 미리 피한다.
- 물이나 나무 자리에 서 있는 플레이어(땅이 생기기 전에 저장된 월드)는 그 셀의 땅이 들어올 때, 또는 접속할 때 가장 가까운 빈 타일로 옮긴다(12타일 안).
- NPC: 집은 생성 건물이라 물에 서지 않는다. 수색 후보와 이사 후보에서 강 건너 건물을 뺀다(`same_bank`: NPC는 다리를 찾지 않는다). 이사 구간의 끝이 물·나무 타일이면 가까운 빈 타일로 옮긴다.
- 강은 직선 판정도 막는다(강 건너는 시야로 보지 못한다. 소리는 그대로 들린다): 좀비가 직선으로 갈 수 있는지와 볼 수 있는지가 같은 질의라서다(docs/15 F34-012).

**이전 월드(생성기 버전 1로 만든 월드)**: 이 버전으로 처음 시작할 때 셀 저장 문서가 있는 셀 전부가 그 월드의 "이전 셀(legacy cell)"이 된다(`ProceduralMapService`가 셀 저장소의 id 목록에서 한 번 찾아 월드 문서 `systems.procedural_map.legacy_cells`에 적는다. 월드 문서의 `generator_version`은 2가 된다. `schema_version`은 1 그대로). 생성기는 이전 셀을 버전 1과 **비트까지 같게** 계획하고(같은 건물·같은 id, 새 종류 없음: main의 버전 1 계획 전체의 해시와 비교하는 테스트가 있다) 강·나무를 주지 않는다. 그래서:
- 이미 생성된 셀은 그대로다. 반쯤 지어진 채 저장된 셀은 버전 1 계획대로 마저 짓는다. 셀 기록의 `generator_version`은 1로 남는다.
- 아직 생성되지 않은 셀은 새 생성기(버전 2)를 쓴다. 마을·길 자리가 같아서 블록은 이어진다.
- **경계에서**: 강은 이전 셀 앞에서 끊기고 뒤에서 이어진다(이전 셀과 물 사이의 변은 기슭으로 막힌다). 숲도 이전 셀에는 없다. 이전 셀에 떨어진 landmark 자리는 그 월드에서 그냥 없다(마을이 대부분 탐험된 월드는 그 마을에 새 종류 건물이 적다).
- 내용이 없어 저장 문서가 없던 셀(지나가기만 한 들판)은 새 셀이다: 강·숲이 생길 수 있다. 거기 서 있던 플레이어는 위 규칙으로 옮겨진다.
- 생성 맵이 없던 때 저장된 월드도 같은 규칙이다(저장 문서가 있는 셀 = 이전 셀).
- 목록에 없는데 기록이 옛 버전인 셀(손으로 합친 저장)은 올라올 때 목록에 들어간다.
- 땅에는 셀 기록이 없다. 앞으로 지형 규칙을 바꾸면 그때의 "이미 본 땅"을 가릴 방법을 새로 정해야 한다(docs/15 F34-016).

**클라이언트(NetModule `TerrainNet`, RPC 없음)**: 접속 스냅샷 조각 `modules.TerrainNet` = `{world_seed: "정수 문자열", generator_version, legacy_cells: [셀 id], world_half_extent_m, grid_module_m, fingerprint}`(생성 맵이 없는 서버는 `{}`). 클라이언트(`ClientTerrain`)는 모든 값을 검증하고, 자기 `procedural_map_settings.tres`와 `WorldCellNet`의 맵 배치로 같은 생성기를 만들어 `layout_fingerprint()`가 서버 것과 같을 때만 땅을 안다(다르면 경고 한 번, 아무것도 그리지 않는다: 틀릴 수 있는 맵은 그리지 않는다). `TerrainVisuals`가 플레이어 둘레 반경 3셀의 물·다리·나무·바닥 색·길 띠를 프레임당 2셀씩 임시 모습으로 만든다(`TerrainPresentationSettings`). 표시일 뿐이고 충돌은 서버가 정한다. `PROTOCOL_VERSION` 21 → 22(21은 F-31).

**테스트**: `procedural_map_variety_test.gd`(순수: 종류·분포·루팅·평면 도달·강·다리·숲·결정론·버전 1 해시), `procedural_terrain_service_test.gd`(월드: 고정 막힘, 강·다리·나무의 이동·시야·길찾기·배치 거부, 플레이어 옮기기, 버전 1 월드 불러오기, NPC 집·기슭), `procedural_terrain_measure_test.gd`(측정), `terrain_net_test.gd`·`terrain_visuals_test.gd`·`terrain_visuals_measure_test.gd`·`terrain_view_test.gd`(클라이언트).

### 17.17 F-32 포섭, 동행, 적대

- **수락 판정**. 서버가 `같이 가자`를 처리할 때 F-31의 요청 기록과 신호를 남기고, `NpcBonds.recruit`가 실제 수락 여부를 정한다. 성격 비중은 60%다. 친화성·외향성·위험 감수와 낮은 이기심·신경증이 수락 쪽으로 작용한다. 나머지는 신뢰·호감·의존·원한·두려움을 반영한다. 배고픔·갈증·부상과 받은 선물은 수락 확률을 높이는 쪽으로, 휴대한 근접 무기·공격 전력·목격한 살해·기존 동료 수는 반대쪽으로 점수를 바꾼다. 판정은 난수 없이 수행한다. 반응형 대사는 `lines_ko.tres`에 있다.
- **거점과 자유의지**. 플레이어의 첫 포섭이 그 플레이어의 현재 서버 좌표를 거점으로 정한다. `여기가 우리 집이야`로 공유 거점을 옮기며, 이후 포섭되는 동료도 그 거점을 사용한다. 위치는 월드·셀 문서에 밀리미터 정수 좌표로 저장한다. 거점에서 쉬거나 자고, 생성 건물은 거점 중심의 기존 수색 반경 안에서만 뒤진다. 찾은 물자는 소지한다. 포섭 중인 NPC는 독립 이사를 시작하지 않으며, 허기·갈증 위험이 오래가거나 주인에게 맞고 두려움·원한이 커지면 스스로 결별한다. 결별 뒤에는 자기 집과 독립 생존 규칙을 다시 쓴다.
- **동행 명령**. 대화의 `동료에게 부탁하기`에서 `따라와`, `여기서 기다려`, `집으로 돌아가`, `여기가 우리 집이야`를 고른다. 명령을 실행하기 직전에 서버에서 소유 관계와 대화 조건을 다시 확인하고, 성격·신뢰에 따라 거절할 수 있다. 동행은 약 2.5m 간격을 두고 기존 경로 및 이동 실행기로 활성 셀 경계를 건넌다. 동료는 상태가 허용하면 주인 주위의 좀비와 싸운다. 위험, 먹기, 자기 치료, 수면은 이동 요청을 끊을 수 있다. 연결 종료는 동행을 그 위치의 대기로 바꾼다. 셀이 내려간 상태에서의 연결 종료는 대기 전환을 월드 문서에 기록해 다음 셀 읽기에 적용한다.
- **적대와 생존**. 무기 든 낯선 사람, 가까이 따라붙는 상대, 틀어진 대화 또는 피해를 준 플레이어에게 성격에 따라 원한이 생긴다. 현재 동료인 플레이어는 공격 대상으로 삼을 수 없다. 독립 NPC가 집 근처에서 공격받으면 F-30 이사 사유도 기록한다. F-25의 살아 있는 목격자가 거리와 시야를 통과한 NPC 사망을 기억하며 F-31의 플레이어별 평가가 이를 읽는다. NPC는 시야와 추격 거리 안에서 타깃에게 접근하고, 실제 타격 직전에 대상의 온라인·생존 상태, 원한·후퇴·쿨다운, 무기 사거리·부채꼴, 막힌 시야를 검사한다. 서버의 근접 피해 계산과 생존 피해 처리, 무기 내구도, 소음을 쓴다. 체력이 성격별 후퇴선 아래로 떨어지면 도망간다.
- **저장**. NPC의 `bond` 구성 요소 문서 버전은 1이다. 주인, 명령, 거점·대기 좌표, 결별 정보, 원한·후퇴·타격 시간이 셀 문서에 들어간다. `systems.npc.stages.bonds` 문서 버전 1은 플레이어별 거점과 메모리에 없는 동료까지 포함하는 인덱스, 보류 중인 연결 종료를 가진다. 기존 월드 문서는 두 항목이 없으면 기본 상태를 사용한다. 추격 중의 마지막 관찰은 런타임에서 다시 계산한다.
- **네트워크와 표시**. 프로토콜 22(F-34 병합 전 기준). `NpcNet` 전체 행 마지막에 상태 인덱스 `none / companion / hostile`를 붙인다. 원한 대상 연결은 `적대`를 보고, 그 밖의 연결은 NPC가 합류했다면 `동료`를 본다. 신뢰 수치·소유자 ID·원한 대상 목록은 행에 들어가지 않는다. `npc_stance_changed`, `npc_swung`은 알려진 NPC의 순서 있는 reliable 채널 0 이벤트다. `npc_swung`은 NPC ID·휘두른 방향·월드 시간으로 표시용 움직임을 재생한다. 위치 스냅샷과 대화·명령의 기존 전송 채널을 사용한다.

### 15.3.3 훨씬 넓은 맵과 여러 가지 집(F-35, 생성기 버전 3)

사용자 지시(2026-11-30): "맵 크기도 엄청 크게 집도 엄청 모양 다양하게, 트레일러 집도 있고 여러 종류로 빌라촌, 주택촌 다양하게". §15.3.1·§15.3.2의 생성 맵에 더한다(이 절도 파일 끝에 붙였다). 수치와 세부 규칙은 전부 임시다(docs/15 §30, F35-001~). 배치·평면은 새로 만든 것이고 다른 게임의 맵을 베끼지 않았다.

**크기**: 기본 월드가 8km × 8km가 됐다(`gameplay_settings.world_half_extent_m` 4000, `world_cell_settings` 경계 ±4000). 셀은 50m 그대로라 160 × 160칸이다. 크기는 설정이고, 생성기는 셀 단위로 늦게 만들므로 맵 전체를 미리 만들지 않는다.

**바뀌지 않는 것**: 셀 = 블록, 셀 경계 = 길, 셀 단위 지연 배치, 건물 id(`gen_<x>_<z>_<n>`), 셀 기록 형식, F-34의 건물 종류와 자리 규칙, 강·숲·다리 규칙. `GENERATOR_VERSION`은 3이고 시드에 넣는 버전(`LAYOUT_SEED_VERSION`)은 1 그대로다.

**옛 사각형과 바깥 땅**: 원점 둘레 `core_half_extent_m`(2000m: 버전 1·2의 4km 월드) 사각형은 버전 2가 놓은 그대로 놓는다. 같은 난수 흐름으로 같은 마을·길·강·숲·landmark 자리가 나온다. 그 바깥은 다른 난수 흐름(`towns_outer`, `roads_outer`, `rivers_outer`, `forests_outer`)으로 채운다.

- 바깥 마을: `outer_town_count`번 시도, 반지름 `outer_town_min_radius_m`~`outer_town_max_radius_m`. 원이 옛 사각형에 닿지 않는 자리만 받는다(옛 사각형의 어떤 셀도 속한 마을이 바뀌지 않는다). 길은 먼저 만든 가장 가까운 마을로 L자로 잇는다(옛 사각형을 지날 수 있다).
- 강: 옛 강(`river_count`)은 함수의 그래프라 새 맵 끝까지 그대로 이어진다. 바깥 강 `outer_river_count`개는 옛 사각형 밖의 띠에만 놓인다.
- 숲: `outer_forest_count`번 뽑고, 중심이 옛 사각형 안이면 버린다.
- 월드가 옛 사각형보다 크지 않으면 바깥 땅이 없다(작은 테스트 월드는 그대로다).

**구역(district)**: 버전 3이 계획하는 마을 셀은 구역을 가진다(`ProceduralMapGenerator.district_of(cell)`, `ProceduralCellPlan.district`). 마을 중심에서의 깊이(0~1000)와 방향(16개 부채꼴, 마을마다 돌린 수가 다르다)으로 정한다. 부채꼴은 정수 계산만 쓴다(기계마다 같다).

| 구역 | 어디 | 블록에 서는 것 |
|---|---|---|
| `CENTER` | 깊이 ≤ `commercial_core_percent`(35%) | 상가 블록(`commercial_block_percent`), 아니면 빌라 블록 또는 아파트 블록(`apartment_block_percent`). 작은 마을은 상가 아니면 단독주택 |
| `VILLA` (빌라촌) | 깊이 ≤ `villa_depth_max_permille`, 부채꼴 7/16 | 빌라 블록: 필지 3×3·4×3·3×4·3×2·2×3, 여백 1타일, 여러 가구가 사는 작은 건물이 빽빽이 |
| `DETACHED` (주택촌) | 나머지 | 단독주택 블록: 필지 2×2~4×3, 여백 2타일, 필지마다 집 하나. 긴 필지는 `outbuilding_percent`로 끝의 6타일을 차고·헛간에 준다 |
| `TRAILER` (트레일러 파크) | 깊이 ≥ `trailer_depth_min_permille`, 부채꼴 1/16 | 블록 가운데 통로(4타일) 양쪽에 자리 줄. 자리는 폭 6타일(싱글)·9타일(더블), 트레일러는 줄을 가로질러 놓인다 |
| `INDUSTRIAL` (공업 변두리) | 깊이 ≥ `industrial_depth_min_permille`, 부채꼴 2/16 | 작업장·보관 창고·정비소 |

반지름이 `district_min_town_radius_m`(200m)보다 작은 마을은 작은 마을이다: 가운데 상가, 둘레 단독주택, `village_trailer_percent`의 확률로 트레일러 파크 하나. landmark 블록은 F-34 규칙 그대로 구역과 무관하게 놓인다(옛 사각형의 landmark 자리를 지키려고 바꾸지 않았다). 숲 속 길 없는 셀은 `forest_cabin_per_10000`의 확률로 오두막을 가진다.

**집 평면(`ProceduralHouseLayout`)**: 원형에 `shape`(발자국), 평면 `house`·`units`, `unit_span_tiles`, `back_door_percent`, `door_on_long_side`가 생겼다.

- 발자국: `rectangle`, `l`(모서리 하나를 잘라냄), `t`(긴 변 한쪽의 두 모서리), `u`(긴 변 가운데: 안마당), `z`(마주 보는 두 모서리). 잘라낸 사각형은 `MapBuildingDefinition.cut_rects`(건물 첫 타일 기준)에 있고, 남는 팔은 3타일 이상이다. 바깥벽은 발자국을 따라 서고(`MapBuildingPlan.structure_pieces`), 문·보관함·NPC의 침대·물·서는 자리는 발자국 타일에만 놓인다(`has_tile`, `is_wall_tile`).
- `house`: 가장 큰 방을 긴 변을 가로질러 자르기를 `max_partitions`의 절반~전부만큼 되풀이한다(방 최소 변 `unit_span_tiles`). 벽마다 문 하나. 그래서 방 1개부터 10개 이상까지 나온다. `back_door_percent`로 다른 변에 뒷문.
- `units`: 긴 변을 따라 가구를 나란히 놓는다(가구 폭 `unit_span_tiles`). 가구마다 앞쪽 긴 변에 바깥문 하나, 깊이 5타일 이상이면 뒷방. 가구 사이 벽에는 문이 없다. 빌라·듀플렉스가 쓴다. 층은 없다: 여러 층 빌라는 F-11(여러 층 건물) 뒤의 일이다.
- 발자국의 모든 타일은 바깥문에서 걸어서 닿는다: 자른 결과 막힌 방이 생기면 벽 하나를 문으로 바꾼다(`_open_closed_rooms`). 테스트가 새 건물 전부를 걷는다.
- 트레일러: 싱글은 10~13 × 3~4타일(F-33의 `rooms` 평면, 방 1~3개), 더블은 10~13 × 6~7타일(`house`). 문은 긴 변에 있다.

**새 원형** (전부 `since_version = 3`):

| 구역 풀(`zone`) | 원형 → `building_type` |
|---|---|
| `detached` | `starter_house`·`bungalow`·`ranch_house`·`narrow_house`·`wide_house`(직사각형), `l_house`·`t_house`·`u_house`·`z_house`(발자국), `duplex`(두 가구) → `house` |
| `outbuilding` | `garage` → `garage`, `yard_shed` → `shed` |
| `villa` | `villa_pair`·`villa_row`(가구 나란히), `villa_l`·`villa_block`(방 많은 건물) → `villa` |
| `apartment` | `apartment_block`·`apartment_slab`(복도식) → `apartment` |
| `trailer` | `trailer_single`·`trailer_double` → `trailer` |
| `industrial` | `workshop` → `workshop`, `storage_depot` → `warehouse`, `repair_garage` → `garage` |
| `cabin` | `forest_cabin`·`hunting_lodge`(L) → `cabin` |
| `rural` | `farmhouse_l`(L) → `house` |

NPC가 살 수 있는 종류(`NpcHomeSettings.home_building_types`)는 `house`·`villa`·`trailer`·`apartment`·`cabin`이다. 수색·이사는 그대로 `generator().plan_cell()`을 쓴다.

**셀의 조각 수 상한**: 블록은 그 건물들의 변 조각(벽·문)이 `max_edge_pieces_per_cell`(320)에 닿으면 더 채우지 않는다. 셀 하나를 짓고·저장하고·올리는 비용이 조각 수에 비례하기 때문이다(docs/15 §30.1).

**이전 월드**: 이전 셀(legacy cell)이 버전을 가진다. 버전 1 셀은 월드 문서의 `legacy_cells`, 버전 2 셀은 `legacy_cells_2`에 있다.

- 버전 2 월드(4km)를 버전 3으로 처음 시작하면: 저장 문서가 있는 셀 중 버전 1 목록에 없는 셀이 전부 버전 2 이전 셀이 된다(월드 문서를 복원할 때 한 번 찾는다). 셀 격자의 경계가 달라졌으므로 `WorldPersistence`가 저장된 셀을 새 격자로 한 번 다시 나눠 저장한다(셀 크기가 같아 셀 id는 그대로다).
- 버전 3 생성기는 "버전 2로 동작하는 생성기"를 안에 하나 가진다(옛 사각형만 아는, `as_version = 2`). 이전 셀의 계획·강·나무는 전부 거기에 묻는다. 그 생성기는 다시 버전 1 셀을 버전 1대로 계획한다. main의 버전 2 계획·지형 전체(6400셀)를 해시해 두고 테스트가 비교한다(기본 시드와 시드 777).
- 결과: 탐험한 셀은 서 있는 그대로이고, 옛 4km 안의 탐험하지 않은 셀은 같은 마을·길·강 위에 버전 3의 구역과 집으로 채워지고, 4km 밖은 새 땅이다. 플레이어·NPC·구조물의 위치는 바뀌지 않는다.
- 4km보다 큰 월드를 버전 2로 만든 경우(기본값을 바꿔 쓴 경우)는 지원하지 않는다: 옛 사각형을 `core_half_extent_m`로 본다.

**네트워크**: `PROTOCOL_VERSION` 24. `TerrainNet` 접속 조각에 `legacy_cells_2`가 더해졌다(키 7개). 클라이언트는 전처럼 같은 생성기로 땅과 건물 계획을 계산하고 지문(`layout_fingerprint`)이 같을 때만 그린다. 지문에는 옛 사각형, 마을별 부채꼴 회전, 이전 셀의 버전, 새 설정값이 들어간다.

**클라이언트 그림**: `BuildingDecorLayout.profile_of`가 새 종류를 기존 프로필로 돌린다(`villa`·`trailer`·`apartment`·`cabin` → `house`, `workshop` → `garage`). 발자국이 잘린 집은 지붕과 바닥판이 둘레 사각형 전체를 덮고(잘린 자리는 처마 밑 마당처럼 보인다), 잘린 타일에는 가구를 놓지 않는다. 종류별 모델은 미술 후속 작업이다(목록은 notes/f35-bigger-map-housing.md).

**셀 올리기**: `max_preload_loads_per_refresh`가 2에서 1이 됐다(탐험한 마을 셀 하나를 파일에서 올리는 데 약 30ms: docs/15 F35-014).

**테스트**: `tests/unit/procedural_map_housing_test.gd`(순수 데이터: 결정론, 버전 2 해시, 옛 사각형 유지, 구역, 종류별 수와 분포, 모든 집 걷기, 이웃 집 다양성), `tests/unit/procedural_map_wide_world_test.gd`(월드 안: 먼 곳의 플레이어, 버전 2 월드 불러오기, NPC 집), `tests/unit/procedural_housing_measure_test.gd`(측정).

### 15.1.2 셀을 워커 스레드에서 읽기(F-36, `WorldCellLoadJob`)

탐험한 마을 셀 하나를 파일에서 올리는 데 한 틱이 넘게 걸렸다(docs/15 F35-014). 그 가운데 월드를 보지 않는 부분(파일 읽기, JSON 풀기, 마이그레이션, 구조물 문서를 `StructureInstance`로 바꾸고 정의와 맞춰 보기)을 `WorkerThreadPool` 스레드로 옮겼다. 서버 스레드에는 "이미 메모리에 있는 것과 겹치는지 보고 등록하기"만 남는다. 저장 포맷, 프로토콜, 셀 상태 종류(`WorldCellLifecycle`)는 바꾸지 않았다.

**켜고 끄기**: `AppSettings.background_cell_loads`(기본 켬) → `WorldPersistence`(다섯째 인자, 기본 끔) → `WorldCellService.set_background_loading`. 전용 서버만 켠다. 테스트와 도구가 직접 만든 `WorldPersistence`·`ServerComposition` 월드는 꺼져 있어서 모든 셀을 그 자리에서 서버 스레드로 올린다(전과 같은 경로, PERF-1의 `background_world_saves`와 같은 방식).

**무엇이 워커로 가는가**: 바깥 사전 로딩 고리의 셀만이다(`_load_wanted`의 `outer`: 지금 설정에서는 진행 방향 앞쪽 줄). 지금 필요한 셀(활성 영역과 그 옆 고리), `load_cell_now`, 떠돌이 엔티티의 셀, 저장소가 없는 월드는 전처럼 서버 스레드에서 바로 올린다. 한 번 볼 때 `max_preload_loads_per_refresh`개까지 시작하고, 워커에 있는 셀이 `max_loads_in_flight`개면 더 시작하지 않는다.

**흐름**:
1. 서버 스레드: 셀을 `LOADING`으로 바꾸고 `WorldCellLoadJob`을 만든다. 이때 저장소가 읽개(`WorldCellStore.Reader`, `load_cell_reader`)를, 각 시스템이 풀개(`ServerSystem.cell_document_decoder` → `ServerWorld.cell_document_decoders`)를 준다.
2. 워커: `Reader.read()` → `WorldCellDocument.decode_systems()`. 결과를 뮤텍스 아래에 둔다. 워커는 월드·엔티티·로거를 건드리지 않고, 문제는 경고 목록으로 돌려준다.
3. 서버 스레드: `WorldCellService.step`이 틱마다 끝난 작업을 **요청한 순서대로**, 틱당 `max_load_applies_per_tick`개까지 적용한다(`ServerWorld.restore_cell_document(cell_id, document, decoded)` → `ServerSystem.restore_cell_decoded`). 셀 하나는 한 틱의 한 단계에서 통째로 들어온다. 그 뒤가 전과 같은 `LOADING → PRELOADED`, `cell_loaded`다.

**지키는 것**:
- **절반만 들어온 셀은 없다.** `LOADING`인 셀은 메모리에 아무것도 없고(`is_cell_loaded` 거짓) 아무것도 들어갈 수 없다(건축·이동·스폰 규칙은 전부터 "로드된 셀"만 허용한다). 적용은 셀 단위로 한 번에 한다. 셀 하나의 적용을 여러 틱에 나누지는 않았다(나누면 반쯤 지어진 집이 보이는 틱이 생기고, 재 보니 한 번에 해도 한 틱 안이다: docs/15 §31).
- **순서는 서버 스레드에서 올릴 때와 같다.** 워커가 끝나는 순서와 상관없이 요청 순서로 적용한다. 서버 스레드에서 바로 올리는 셀은 먼저 요청된 워커 작업을 전부 기다렸다가 올린다. 달라지는 것은 "어느 틱에 들어오는가"뿐이다.
- **필요해지면 바로 끝낸다.** `LOADING`인 셀이 지금 필요한 고리에 들어오거나, `load_cell_now`가 부르거나, 그 셀에 떠돌이 엔티티가 생기면(저장 직전 `adopt_strays` 포함) 서버 스레드가 그 작업(과 그 앞의 작업들)을 기다려서 적용한다. 그래서 "활성 셀은 메모리에 없는 셀과 맞닿지 않는다"가 그대로다. 플레이어가 아직 올라오는 중인 셀로 걸어 들어갈 수 없다.
- **다시 요청하지 않는다.** `LOADING`인 셀은 `UNLOADED`가 아니므로 다음에 볼 때 건너뛴다. 읽기는 셀마다 한 번이다.
- **`LOADING`인 셀은 저장도 해제도 되지 않는다.** 아무도 원하지 않게 돼도 끝까지 올라온 뒤에 보통 규칙(`unload_delay_sec`)으로 나간다. 월드 저장은 메모리에 있는 셀만 쓰므로 `LOADING`인 셀의 파일은 그대로 남는다.
- **실패는 서버 스레드에서 같은 방식으로 보고한다.** 워커가 읽지 못했거나(파일 손상 등) 풀개가 문서를 거부하면 적용할 때 `failed_load_count`가 오르고, 셀 id와 함께 로그를 남기고, `UNLOADED`로 돌아가 `retry_delay_sec` 뒤에 다시 시도한다(로그 문장은 서버 스레드 경로와 같다).
- **종료**: `NetworkService.stop()`이 마지막 저장 전에 `cancel_pending_loads()`를 부른다. 워커를 전부 기다리고 읽은 것을 버린다(그 셀들은 메모리에 들어온 적이 없고 저장에 그대로 있다). 월드가 그냥 사라질 때도 `WorldCellService`가 남은 작업을 기다린다. 모든 `WorkerThreadPool` 작업은 정확히 한 번 기다린다.

**저장 파일 동시 접근**(`SaveService._io_mutex`): 저장은 한 워커에서 쓰고 셀은 다른 워커(또는 서버 스레드)에서 읽는다. 저장이 새 파일을 바꿔 넣는 구간(백업 복사 → 이름 바꾸기 → manifest)과 읽는 쪽이 manifest·셀 파일의 글자를 읽는 순간이 서로 겹치지 않게 프로세스 하나에 뮤텍스 하나를 뒀다. Windows에서 이미 있는 파일 위로 이름을 바꾸면 "지우고 옮기기"라서, 그 틈에 읽으면 manifest가 없는 것처럼 보여 셀이 비어 있다고 올리거나 셀 파일 대신 백업 사본을 올릴 수 있었다(서버 스레드에서 읽던 전에도 있던 틈이다). JSON 풀기와 마이그레이션은 잠금 밖에서 한다.

**풀개를 가진 시스템**: 지금은 `BuildingService`뿐이다(`decode_structures`: `_read_structures`에서 월드를 보지 않는 절반. 나머지 절반 `_take_decoded`가 서버 스레드에서 id·슬롯 겹침을 본다). 서버 스레드 경로도 같은 두 함수를 차례로 부르므로 결과가 같다. 보관함·좀비·NPC·바닥 아이템은 전처럼 적용할 때 서버 스레드에서 푼다(마을 셀에서 합쳐 1ms 미만).

**설정**(`world_cell_settings.tres`, PROVISIONAL): `max_preload_loads_per_refresh` 1 → 2(F-33 때 값으로. 이제 "한 번 볼 때 시작하는 읽기 수"다), `max_load_applies_per_tick` 1, `max_loads_in_flight` 4.

**진단**: `WorldCellService.background_load_count`, `forced_load_count`(필요해져서 기다린 횟수), `pending_load_count()`, `ready_load_count()`, `last_load_main_usec`(마지막 셀 하나가 서버 스레드에서 쓴 시간).

**테스트**: `tests/unit/world_cell_background_load_test.gd`(P0: 서버 스레드 경로와 같은 월드인지 — 메모리 저장소와 실제 파일, 전체 저장 문서 글자 비교 / 틱당 적용 수와 순서 / 다시 요청·필요해짐·원하지 않게 됨 / 저장 중과 떠돌이 / 백그라운드 저장과 동시에 12번 돌려 읽기 / 워커 실패와 손상된 파일 / 취소와 월드 소멸), `tests/unit/world_cell_background_load_measure_test.gd`(측정).

### 15.1.3 접속·부활·먼 이동 때 주변 셀을 나눠 올리기(F-37)

§15.1.2에서 워커로 간 것은 바깥 고리의 셀뿐이었다. 플레이어가 탐험한 곳에 접속하거나, 새 캐릭터로 스폰 지점에 서거나, 멀리 옮겨지면 "지금 필요한 셀"(지금 설정에서 주변 7×7 = 49칸)이 전부 `UNLOADED`이고, 그 전부를 한 번의 살펴보기(`refresh`)에서 서버 스레드가 올렸다. 탐험한 마을 한가운데면 그 한 번이 약 0.8초다(docs/15 §32.1). 그동안 서버는 다른 플레이어의 틱도 돌리지 못한다.

**바뀐 것**(백그라운드 읽기가 켜진 서버에서만. 꺼져 있으면 셀을 올리고 켜는 순서와 틱이 전과 같다):
- **서버 스레드에서 바로 올리는 것은 플레이어가 서 있는 셀 하나다**(`WorldCellSettings.sync_load_radius_cells` 0: 플레이어 셀에서 이 칸 수 안의 셀). 나머지 필요한 셀은 가까운 것부터(거리, 그다음 셀 id) 워커에 맡기고 `LOADING`으로 둔다. 적용은 §15.1.2 그대로다: 요청한 순서대로, 틱당 `max_load_applies_per_tick`(1)개, 셀 하나는 통째로.
- **이웃이 `LOADING`인 셀은 `ACTIVE`가 되지 않는다.** 활성이어야 하는 셀은 메모리에 들어와도 `PRELOADED`(얼어 있음)로 기다리다가, 마지막 이웃이 들어온 그 틱에 활성이 된다(`_settle_arrivals`). 그래서 "활성 셀은 메모리에 없는 셀과 맞닿지 않는다"가 모든 틱에서 그대로다. 안쪽부터 켜진다: 플레이어 셀(옆 8칸이 들어오면), 그 옆 8칸(둘째 고리가 들어오면), 그다음 16칸.
- **플레이어는 자기 셀 옆 8칸이 들어올 때까지 그 자리에 서 있다**(`is_player_arriving`, `ServerSystem.player_movement_multiplier` 0). 메모리에 없는 셀로 걸어 들어가거나 아직 없는 벽을 지나갈 수 없게 하기 위해서다. 서버는 계속 틱을 돌고, 다른 플레이어는 그대로 움직이고, 붙잡힌 플레이어의 욕구·시간도 흐른다. 측정으로는 8틱(약 0.13초)이다.
- 필요한 셀의 읽기는 `max_loads_in_flight`에 걸리지 않는다(워커 풀이 줄을 세운다). 그동안 바깥 고리(진행 방향 앞쪽)의 새 읽기는 시작하지 않는다.

**클라이언트가 보는 것**: 프로토콜은 그대로다(24). 셀이 들어올 때마다 관심 영역(`CellInterest.notify_cell_loaded`)이 전처럼 그 셀의 엔티티를 알린다. 그래서 접속 직후 약 0.8초 동안 주변 건물이 가까운 곳부터 나타난다. 붙잡힌 것은 따로 알리지 않는다(자기 캐릭터가 잠깐 안 움직인다).

**전과 같은 것**: 걸어서 넘어가는 경우의 바깥 고리 읽기(§15.1.2), 실패 처리(이웃 셀의 읽기가 실패해 `UNLOADED`로 돌아가면 전처럼 활성화도 이동도 막지 않는다. 재시도는 `retry_delay_sec` 뒤), 저장·해제·종료 규칙, 떠돌이 엔티티와 `load_cell_now`는 서버 스레드가 바로 끝낸다.

**순서와 결과**: 저장된 셀이 메모리에 들어온 뒤의 내용은 서버 스레드에서 한 번에 올린 것과 같다(셀 문서 글자 비교, 실제 파일로도 전체 저장 문서 비교). 달라지는 것은 들어오는 순서(id 순 → 가까운 순)와 틱이다. 아직 만들어지지 않은(탐험하지 않은) 셀은 들어온 순서대로 생성 대기 줄에 서므로, 그런 곳에 접속하면 생성된 구조물의 id 번호가 서버 스레드 경로와 다르게 매겨질 수 있다(내용은 시드로 정해져 같다).

**되돌리기**: `sync_load_radius_cells`를 `active_radius_cells + 1` 이상으로 두면 필요한 셀을 전부 그 자리에서 올린다(F-36의 동작). 1이면 옆 8칸까지 그 자리에서 올려서 플레이어를 붙잡지 않는다(대신 접속 틱이 9셀만큼 길다).

**구조물 등록 줄이기**(docs/15 F37-004): 적용의 대부분이던 구조물 등록을 줄였다. 풀개(`BuildingService.decode_structures`)가 슬롯·슬롯 키·정의를 같이 넘기고(`_adopt_decoded`가 다시 계산하지 않는다), 셀 id 문자열을 셀마다 한 번만 만들고, 한 셀의 구조물을 셀 인덱스에 한 번에 넣는다(`WorldCellIndex.put_new_in_cell`: `cells_changed` 한 번). id 검사(`ItemInstance.is_valid_definition_id`, `StructureInstance.is_valid_structure_id`, `ContainerInstance.is_valid_container_id`, `WorldCellGrid.parse_id`)는 `RegEx`를 부를 때마다 만들지 않고 한 번 컴파일해 둔다(정적 변수. 컴파일된 `RegEx`의 `search`는 읽기만 해서 워커에서도 쓴다).

**진단**: `spread_load_count`(워커로 간 필요한 셀), `deferred_activation_count`(활성화를 기다린 셀), `arrival_hold_count`(플레이어를 붙잡은 횟수), `is_player_arriving()`, `waiting_active_cell_ids()`.

**테스트**: `tests/unit/world_cell_join_load_test.gd`(P0: 접속이 서버 스레드에서 올리는 셀 수 / 가까운 순서 / 틱당 적용 수 / 이웃이 들어오는 대로 활성화와 "활성 셀은 메모리에 없는 셀과 맞닿지 않는다"를 매 틱 확인 / 붙잡힌 플레이어는 움직이지 못하고 풀리면 움직임 / 읽기 실패·접속 종료·취소 / 먼 이동과 새 캐릭터 / 서버 스레드 경로와 같은 월드인지(메모리 저장소, 실제 파일) / 설정으로 되돌리기 / 일괄 등록과 id 검사), `tests/unit/world_cell_background_load_measure_test.gd`(측정: 탐험한 마을 접속 전후).
### 15.3.4 좀비 상한을 지역마다(F-38)

임시 가정과 측정은 docs/15 §33, 메모는 notes/f38-zombie-cap.md. 저장 포맷·프로토콜은 바꾸지 않았다.

**왜**: F-38 전의 `max_active_zombies`(64)는 서버 전체에 하나였다. 8km 맵에서 플레이어가 서로 먼 마을에 있으면 한 사람의 마을이 64를 다 쓰고 다른 사람의 마을은 비었다. 그리고 상한 때문에 놓지 못한 생성 좀비는 그 셀이 "완성"으로 기록되어 영영 사라졌다.

**지역**(`ZombieService`, 서버만, 저장·전송 없음):

- 온라인 플레이어의 셀끼리 `area_link_distance_m`(400m = 8셀, x·z 거리 중 큰 쪽) 이내면 같은 지역이다. 다른 플레이어를 거쳐 이어져도 같은 지역이다.
- 메모리에 있는 좀비(시체 포함)는 자기 셀에서 가장 가까운 플레이어 셀의 지역에 센다. 거리가 같으면 플레이어 id가 앞선 쪽.
- 지역이 0개(플레이어 없음) 또는 1개면 상한은 메모리의 좀비 전체가 `max_active_zombies`: F-38 전과 숫자·판정이 같다(같은 비교식 `_zombies.size() >= max_active_zombies`).
- 지역이 2개 이상이면 지역마다 `ZombieSettings.area_budget(지역 수)`: 지역이 `full_budget_area_count`(4)개까지는 각자 `max_active_zombies`(64), 그보다 많으면 천장을 똑같이 나눈 몫(5개면 51, 8개면 32, 최소 1). 모든 지역의 합은 천장 `zombie_ceiling()` = `max_active_zombies × full_budget_area_count`(256)을 넘는 스폰을 받지 않는다.
- 거부되는 것은 `spawn_zombie`뿐이다(`zombie_limit`). 저장된 셀과 함께 돌아오는 좀비는 전처럼 거부하지 않는다(docs/15 P3-022). 지역이 합쳐지거나 몫이 줄어도 좀비를 지우지 않는다: 그 지역은 예산 아래로 내려갈 때까지 새 좀비를 받지 않을 뿐이다.
- 계산: 셀별 좀비 수(`_cell_population`)를 스폰·복원·해제·시체 제거·셀 경계 넘기에서 함께 고치고, 지역별 합은 플레이어가 다른 셀로 가거나 들어오고 나갈 때만 다시 센다(플레이어² + 좀비가 있는 셀 × 플레이어). 그 사이의 변화는 좀비 하나당 플레이어 수만큼의 비교로 반영한다. 결정은 플레이어 셀과 좀비 셀에서만 나오므로 같은 월드 상태는 같은 답을 낸다.
- 공개 함수: `spawn_room_at(world, position) -> int`(그 자리에 지금 더 받을 수 있는 수), `area_count(world)`, `area_population_at(world, position)`, `area_budget_now(world)`, `has_spawn_room()`(어딘가에 아직 자리가 있는가: 지역 하나면 64 미만, 여럿이면 천장 미만).

**미뤄 둔 생성 좀비**(`ProceduralMapService`):

- 셀의 좀비는 전부 놓거나 아직 하나도 놓지 않는다. 마지막 건물을 지은 뒤 그 셀의 지역에 셀의 좀비 전부가 들어갈 자리(`spawn_room_at`)가 없으면, 셀은 건물까지만 지어진 채 기록에 `complete = false`로 남고 "기다리는 셀"이 된다(건물은 끝났으므로 `is_cell_complete`는 참, `is_cell_waiting_for_zombies`가 참).
- 메모리에 있는 동안: `deferred_spawn_retry_sec`(1초, 행동 시간)마다 기다리기 시작한 순서대로 다시 본다. 자리가 있고 **그 셀이 시뮬레이션 중이 아닐 때만**(활성 반경 밖 = 가장 가까운 플레이어에게서 3셀 이상) 놓고 그 틱에 `complete = true`로 바꾼다. 플레이어 옆에서 좀비가 갑자기 생기지 않는다. 저장 중(`SAVING`)인 셀은 건드리지 않는다.
- 메모리에서 나간 뒤: 셀 문서에는 전부터 있던 기록 `{buildings_done = 전부, complete = false}`만 남는다. 다음에 그 셀이 올라오면 "마지막 건물을 막 지은 셀"과 같은 길로 다시 시도한다(서버 재시작 뒤에도 같다). 이 길에서는 전처럼 셀이 시뮬레이션 중이어도 놓는다(접속·순간 이동으로 바로 옆 셀이 올라온 경우. F-33부터 그랬다).
- 두 번 놓이지 않는다: 좀비를 놓는 단계와 `complete = true`가 같은 단계다. "일부만 놓고 나머지를 기억"하려면 셀 기록에 새 필드가 필요해서 하지 않았다.
- 셀 하나가 지역 하나의 예산보다 많은 좀비를 달라고 하면(설정이 그렇게 된 경우) 예산만큼만 놓고 나머지는 `skipped_zombies`로 센다(영영 기다리지 않게).
- 미루지 않는 것: 죽은 플레이어·NPC가 남기는 좀비는 상한이면 전처럼 건너뛴다(docs/15 P2-133, F38-008).

**저장·복원**: `ZombieState`와 셀 문서의 `systems.zombie`는 그대로다. 지역·셀별 수·기다리는 셀 목록은 저장하지 않고, 올라온 것에서 다시 만든다.

### 15.3.5 실제 부산 지도 Phase 0(busan-phase0, docs/00 ADR-030, system id `procedural_map` 그대로)

덧붙임 날짜 2026-12-03. 사용자 원문: "실제 부산 지도" / "처음에는 남구 수영쪽, 나중에 점차 이어 붙이는 걸로 하자" / "일단 그래픽 부담 없이 만들어봐" / "아파트 같은 경우는 2,3,4 층정도만 구현하고 나머지는 계단이 물건으로 막혀있는 식으로 하거나 아니면 입구부터 막혀있는 식으로 조절해". 임시 가정과 측정은 docs/15 §35, 기록은 `notes/busan-phase0.md`. **기본은 꺼져 있다**: 옵션 없이 시작한 서버는 §15.3.1~15.3.4의 절차 생성 맵 그대로다.

**팩**: `data/maps/busan/index.json`과 구역마다 `*.lhmap` 하나(형식 `LHMP` v1, 이진, little-endian, notes §3.2). 변환기는 `tools/busan/`(node, 의존성 없음)이고 원본 자료는 저장소 밖에 둔다. 건물은 브이월드 GIS건물통합정보(CC BY), 도로·물가는 OSM(ODbL)에서 만든다(`CREDITS.md`). 팩에는 셀별 높이(5m 간격), 타일 표면(도로 급·골목·보행로·계단·물·숲·풀), 건물 사각형·종류·층수, 시작 타일이 들어 있다.

**도메인**(`scripts/domain/map_content/busan/`): `BusanMapPack`(읽기·검증), `BusanMapIndex`·`BusanRegionSet`(구역 묶음, 셀 → 구역), `BusanMapGenerator`(셀 계획: `ProceduralMapGenerator`와 같은 `plan_cell` 계약이라 `ProceduralMapService`가 그대로 조각을 놓는다), `BusanCellPlan`·`BusanBuildingPart`(셀 경계를 넘는 건물을 셀별 조각으로), `BusanCellTerrain`(높이, 옹벽·절벽으로 막힌 변, 계단), `BusanBuildingAccess`(높은 건물: 지어지는 층 1, 막힌 입구 `dev_blocked_door`, 계단 자리 가구 더미 `dev_furniture_pile`), `BusanNames`·`BusanNameTable`(지어낸 가게 이름), `BusanMapSettings`(`data/tuning/busan_map_settings.tres`).

**서버**: 맵 종류는 새 월드를 만들 때만 정해진다. `LaunchConfig`의 `--map=procedural|busan_namgu`, `--map-regions=<구역 id,...>` → `CompositionConfig.map_id`·`map_region_ids` → 월드 문서의 `map_id`와 구역 목록(id, 내용 버전, sha256). 저장된 구역의 sha256이 지금 팩과 다르면 시작을 거절한다(BSN-08). 구역은 나중에 덧붙일 수 있고 빼지는 못한다. 부산 월드에는 원점의 개발 아이템·개발 좀비가 없다(원점이 구운 범위 밖). 새 캐릭터는 팩의 시작 타일에 선다(p0: (476.5, 699.5)). 시작 지점에서 `spawn_safe_radius_m`(40m) 안의 타일에는 맵이 처음 놓는 좀비가 서지 않는다(BSN-20). 높이는 서버 규칙에 없다(H1): 이동·경로·시야·전송 좌표는 평면이고, 높이 차가 `wall_step_cm`(100)·`cliff_step_cm`(150)을 넘는 변만 지나갈 수 없는 변이 된다.

**네트워크**: `PROTOCOL_VERSION` 25 → 26(25는 능력 목록). `TerrainNet` 접속 조각에 `map_id`("procedural" 또는 "busan_namgu")와 `regions`(`[[구역 id, 내용 버전, sha256], ...]`, 절차 생성 월드는 빈 배열)가 더해졌다(키 9개). 클라이언트(`ClientTerrain`)는 자기 팩으로 같은 생성기를 만들고, 적힌 팩이 모두 같은 파일이고 지문이 같을 때만 땅과 건물 계획을 안다. 다르면 경고 한 번 뒤 지형을 그리지 않는다(BSN-09). 새 RPC는 없다. 프로토콜 25 클라이언트는 조각을 거절한다.

**화면**(부산 월드에서만, `scripts/presentation/`): `GroundHeight`(표시 전용 정적 높이 조회: 그릴 때만 `lifted()`로 올리고 건축 조준은 `flattened()`로 평면에 되돌린다, 절차 생성 맵에서는 항상 0), `BusanTerrainGeometry`(셀의 땅 메시·색 텍스처·상자 목록 계산), `BusanTerrainVisuals`(셀마다 땅 메시 1개, 계단·옹벽·간판 판 상자 MultiMesh 1개, 위층 껍데기 MultiMesh 1개, 먼 건물 상자, 간판 글자 `Label3D` 풀), `BusanPresentationSettings`(`data/tuning/busan_presentation_settings.tres`), `StructureDressing`(막힌 문·가구 더미를 있는 모델로), `BuildingDecorVisuals._add_shell`(지붕을 껍데기 꼭대기로: `GroundHeight.roof_lift_m`). 구조물(1층 벽)은 관심 반경 2셀까지만 오고 땅은 3셀까지 그리므로, 3셀 이상 떨어진 건물은 상자 하나로 그린다(BSN-22). 그림 설명과 캡처는 docs/11 §18.

**도구**: `tools/capture_walk.gd`(실제 클라이언트 창을 대본대로 걷게 하고 캡처: `goto`, `eye`, `eyerel`, `settle`, `cutout`, `signs`, `info` 등), `tools/perf_bench.sh --map=procedural|busan_namgu`(docs/18: 맵을 고르면 봇이 새 캐릭터 시작 지점에 서고, 맵이 스스로 놓은 좀비도 상한 64에 들어가며, 클라이언트는 드로콜·물체·삼각형·프레임 중앙값을 함께 적는다. `--map` 없이 돌리면 전과 같은 장면·같은 digest다. 큰 맵에서는 `ZSS_PERF_WARMUP_SECONDS`, `ZSS_PERF_READY_SECONDS`, `ZSS_PERF_CONNECT_SECONDS`로 기다리는 시간을 늘린다).

**실행**:

```
godot --headless --path . -- --server --map=busan_namgu --save-root=user://busan_try_saves/<이름>
godot --path . -- --client --connect=127.0.0.1:<포트> --player-key=<키>
godot --headless --path . -- --server --map=busan_namgu --map-regions=namgu_yongho_south --save-root=user://busan_try_saves/<이름>
```

**테스트**: `tests/unit/busan_*_test.gd` 16개 파일(팩, 색인, 생성기, 지형, 출입, 이름, 서비스, 화면 계산, 측정). 묶음 실행(2026-12-03, `--files=busan_,npc,procedural,client_batch,spawn,structure,build,terrain,zombie,test_tiers`): 680개 통과, 실패 0.

**하지 않은 것**: 여러 층(F-11)과 2~4층 출입(BSN-19), 남쪽 구역의 화면 확인, export 빌드에서 팩 읽기, 타이틀 화면의 출처 문구, 치울 수 있는 가구 더미, 실내 천장.

**덧붙임 (2026-12-04, BSN-25): 셀을 짓는 때.** 부산 맵에서는 셀이 메모리에 올라오는 틱(`_on_cell_state_changed`, LOADING → PRELOADED)에 그 셀이나 이웃 셀에 플레이어가 있으면 그 틱에 끝까지 짓는다(`cells_built_ahead`). 배경 로딩(F-37)이 셀을 한 틱에 하나씩 올리므로 한 틱에 한 셀이다. 나머지 셀은 전처럼 줄에서 틱마다 `max_pieces_per_tick` 조각씩 짓고, ACTIVE가 될 때 아직 덜 지어진 가까운 셀은 그 자리에서 마저 짓는다(전의 규칙 그대로, 안전망). 절차 생성 맵은 바뀌지 않는다. 부산 건물의 조각 목록은 건물마다 한 번 만들어 읽기 전용으로 둔다(`ProceduralBuilding.keep_pieces`). 목록을 고치려는 코드는 `duplicate()`해서 써야 한다. 측정과 원인은 docs/15 §35.3.

**덧붙임 (2026-12-04, BSN-26): 접속자에게 보내는 순서.** `CellInterest.update_peer`는 잃는 셀을 셀 순서(x, 그다음 z)로, 얻는 셀을 플레이어의 셀에서 가까운 것부터(같은 거리면 셀 순서로) 알린다. `StructureNetModule.build_join_fragment`는 접속자의 셀만 본다(`_rows_told_to`: 셀 순서, 셀 안에서는 구조물 id 순). 관심 모듈이 없으면 전처럼 구조물 전부다. 메시지 형식과 프로토콜 번호는 그대로다. 측정은 docs/15 §35.3.

**덧붙임 (2026-12-04, BSN-34): 맵만 놓는 구조물.** `StructureDefinition.player_buildable`(기본 true)이 false인 정의(`dev_blocked_door`, `dev_furniture_pile`)는 `BuildingService.try_place`가 정의·회전·영역 검사(`unknown_structure_definition`·`bad_rotation`·`out_of_bounds`) 다음, 사거리 검사(`too_far`) 앞에서 `not_player_buildable`로 거절한다(아무것도 바뀌지 않는다). 서버 규칙으로 놓는 길(`place_structure`·`place_completed_structure`, 맵 생성)은 이 값을 보지 않는다. `StructureCatalog.player_buildable_ids()`가 플레이어가 지을 수 있는 정의 목록이고, 클라이언트의 `BuildPresentation._select`도 그 정의만 고른다. 메시지 형식·저장 형식·프로토콜 번호는 그대로다.

**덧붙임 (2026-12-04, BSN-27 ~ BSN-33): 부산 화면.** 모두 클라이언트 표현층이고 서버·프로토콜·저장은 바뀌지 않았다.

- `BusanTerrainGeometry`(순수 기하): `GroundKind`·`tile_kind`·`kind_color`, `ground_image_bytes(…, with_kind)`(RGBA, 알파 = 종류 × `KIND_ALPHA_STEP` 16), `add_shop_windows`(가게의 문 양옆 진열창 틀·유리 상자), `far_ground_arrays`(그려진 셀을 뺀 먼 땅 메시 배열).
- `BusanTerrainVisuals`: 땅은 `GROUND_SHADER`(`ShaderMaterial`, 매개변수 `ground`·`tiles`·`pixels_per_tile`)로 그린다. 위층 껍데기 셰이더는 창을 칸·층마다 하나씩 그리고, 인스턴스 사용자 값의 w가 1인 상자만 잘라 낸다. 어느 껍데기를 자를지는 `_update_cut` → `_cut_along(has_eye, eye, target)`이 프레임마다(카메라·플레이어가 그대로면 건너뜀) 고른다: 카메라 → 플레이어 선분과 껍데기 상자(`ShellSlot.box`, 먼 건물은 `far_box`)의 교차. `cut_shell_ids()`가 지금 잘린 건물 id다. 먼 땅은 노드 하나(`BusanFarGround`, `_update_far_ground`), 높이는 `BusanMapGenerator.surveyed_height_at_corner`(팩의 실측 높이, 없으면 0과 "모름").
- `ContainerMarkers.sight_blocked`(Callable)를 `ClientView`가 `BuildPresentation.wall_between`으로 잇는다. 판정은 `BuildModePolicy.wall_between(from, to, module_m, mirror, catalog)`(순수 함수: 선분이 지나는 타일 변마다 서 있는 막는 구조물이나 닫힌 문이 있는지). `GroundHeight.is_flat()`이 거짓일 때(부산 맵)만 쓴다.
- `tools/capture_walk.gd`: `farground:0|1` 단계(먼 땅을 숨기고 그리기 호출을 비교).

### 15.3.6 시체 조사(corpse-loot, docs/00 ADR-007·ADR-012 개정, docs/15 §48)

사용자 결정(2026-12-19): "옷은 시체가 가지고 있게", "npc든 좀비든 죽으면 시체조사 가능 / 아이템 파밍가능", "전부 시체 안", "더 오래 남김", "무작위로 조금". 시체는 새 보관함 정의 `body`(`resources/definitions/containers/body.tres`, "시체", 20칸)의 `ContainerInstance`다. 보관함의 세션·꺼내기·셀·저장·복제를 그대로 쓰고, 다른 점만 아래에 적는다. **프로토콜 변경 있음**: 보관함 행에 일곱째 칸이 생겨 `BuildInfo.PROTOCOL_VERSION`을 35로 올렸다(34 클라이언트는 거부된다).

**서버**

| 구성 요소 | 계약 |
|---|---|
| `ContainerInstance.body` | `{}`(보통 보관함) 또는 `{kind, owner_id, yaw}`. `kind`는 `player`·`npc`·`zombie`. 플레이어 시체는 더해서 `look`(시작 외형 문서), `worn`(`{칸: [item_instance_id, option]}`), `wear`(보이는 SurvivorGrooming 단계), `appearance`(13칸 외형)를 가진다. 플레이어였던 좀비의 시체는 `look`·`worn`도 가진다(아래 CL-07). `remove_at`(월드 시각, 0 = 제한 없음). `is_valid_body`, `is_valid_worn_look`(`{}` 또는 정확히 `{look, worn}`) |
| `ContainerService` | `create_body(world, position, slot_count, body, source_key, loot_table_id = "", remove_at)`, `body_source_key(kind, owner_id, generation)`(`body/player/<id>/<세대>`, `body/npc/<id>`, `body/zombie/<id>`), `remove_body(world, container_id, cause)`(안에 남은 아이템은 파기하고 로그), `public_body(container)`, `has_loot_table`. 넣기는 시체이면 `body_no_put`(열린 세션 검사 뒤). `step()`이 `remove_at`이 지난 시체를 지운다 |
| `BodyContainers`(`scripts/domain/containers/body_containers.gd`) | `ServerComposition.create_world`만 잇는다. 플레이어 사망: `SurvivalService.belongings_sink`가 입은 것을 포함한 소지품 전부를 죽은 자리의 시체로 옮긴다(바닥에는 아무것도 놓이지 않음. 시체를 만들지 못하면 예전처럼 바닥). 시체가 좀비로 일어나면(`ZombieService.player_zombie_spawned`) 내용물이 그 좀비가 지니는 인벤토리로 가고 시체 보관함은 사라진다. NPC: `NpcHealth.belongings_sink`, `npc_rose`(좀비에게), `npc_body_removed`(함께 사라짐). 좀비: `zombie_killed`에 시체 보관함을 만든다. 사람이었던 좀비(`ZombieLook.ORIGINS`)는 지니던 것, 일반 좀비는 `ContainerSettings.zombie_body_loot_table_id`(`zombie_body`)를 처음 수색할 때 한 번 굴린다. `corpse_removed`에 함께 사라진다. 플레이어 시체가 일어날 때 `{look, worn}`(입은 아이템과 칸의 연결)을 `ZombieService.give_carried_inventory(zombie_id, inventory_id, worn_look)`로 좀비에게 넘기고(`ZombieState.worn_look`, 살아 있는 좀비의 모습은 바꾸지 않음), 그 좀비가 죽으면 자세한 외형이 있을 때(`ZombieLook.has_detail`) 좀비 시체의 `body`에 합친다. 입은 것이 든 시체는 소지품을 옮긴 뒤 `refresh_body_row`로 행을 한 번 더 보낸다 |
| 수색(CL-08) | 모든 시체는 처음 열 때 한 번 `ContainerSettings.search_duration_sec`(1.5초, PROVISIONAL) 동안 수색한다. 중단 규칙은 보관함과 같고, 다시 열면 바로 열린다. 굴릴 표가 없는 시체(사람 시체)도 수색되며 아무것도 더하지 않는다(`container searched` 로그, 행 갱신) |
| 수명 | 플레이어 시체 `ContainerSettings.player_body_remove_delay_sec` 600(PROVISIONAL CL-01), 좀비 시체 `ZombieSettings.corpse_remove_delay_sec` 600(이전 30, CL-02). NPC 시체는 NPC 몸이 사라질 때 |
| 칸 수 | `max(주인 인벤토리의 칸 수, 옮길 묶음 수)`(일반 좀비는 정의의 칸 수): 소지품이 넘쳐도 하나도 잃지 않는다 |

**저장**: 시체는 보관함 셀 문서(`CELL_SCHEMA_VERSION` 2)에 `body`·`remove_at`과 함께 저장된다. 스키마 1 문서는 시체 없는 보관함으로 읽는다. 좀비가 지니는 인벤토리는 좀비 문서(`ZombieService.SCHEMA_VERSION`·`CELL_SCHEMA_VERSION` 2부터, 지금 3, `inventory_id`와 `carried` 스냅샷)에 들어가고 셀 해제·복구 때 함께 메모리를 떠났다 돌아온다. 스키마 1은 지니는 것 없이 읽는다. 좀비 항목은 선택 키 `worn_look`(비어 있으면 쓰지 않음, 스키마 2 그대로)을 가질 수 있고, `is_valid_worn_look`이 아니면 손상된 저장으로 거부한다. 저장본의 `wear` 단계는 JSON이 실수로 돌려주므로 `public_body`가 `SurvivorGrooming.from_saved`로 정수로 되돌린다.

**네트워크**: 보관함 행 `[container_id, definition_id, x, y, z, searched, body]`, 접속 조각 `schema_version` 2. `body`는 `public_body`: `{}` 또는 `{kind, owner_id, yaw}`, 플레이어 시체는 더해서 `{look, wear, appearance}`. `look`은 시작 외형에 아직 시체 안에 있는 입은 아이템을 입힌 것(`WardrobeService.compose_look`)이라, 입은 것을 꺼내면 행이 바뀌어 그 칸이 시체 모습에서 빠진다. 플레이어였던 좀비의 시체는 `{kind, owner_id, yaw, look}`(같은 방식으로 합성한 `look`, 있을 때만)이다. 입은 아이템의 ID(`worn`)와 내용물은 행에 없다. 내용물은 연 사람에게만 간다(§15.3 그대로).

**클라이언트**

- `ClientContainerState.is_valid_body`: `{}` 또는 알려진 `kind`, 1~64자 `owner_id`, 유한한 `yaw`. 플레이어가 아니면 키가 정확히 셋(좀비 시체는 비어 있지 않은 완전한 `look`을 더해 넷도 된다), 플레이어면 정확히 여섯이고 `look`은 `{}` 또는 `SurvivorLook.check_document`를 통과하고 결과와 같은 문서, `wear`는 `SurvivorGrooming.is_valid`, `appearance`는 문자열 키·값 32칸 이하. 거울 항목은 `KEY_BODY`에 복사본을 둔다.
- `ContainerMarkers`는 시체 행에 상자와 이름표를 그리지 않는다.
- `BodyVisuals`(`scripts/presentation/body_visuals.gd`): 플레이어 시체 행마다 누운 인물 하나(자세한 외형이면 `SurvivorParts`, 아니면 13칸 `StyleAActor`). 이름표는 없다. 행의 `body`나 놓인 높이가 바뀔 때만 다시 만든다. 시야 원뿔 밖이면 숨긴다. NPC·좀비 시체는 그 NPC·좀비의 누운 몸이 그대로 그려진다. 좀비 시체 행의 `look`은 좀비 ID별로 모아 두고(`zombie_look_of`), 바뀌면 `sync`가 참을 돌려 `ClientView`가 좀비 그림을 다시 맞춘다. `ClientView._show_turned_zombie`는 죽은 좀비에 그 `look`이 있으면 좀비의 `detail` 대신 그것으로 그린다(살아 있는 동안의 모습과 클라이언트의 좀비 외형 거울은 그대로).
- `ClientView._player_shown`: 죽은 플레이어의 시체가 보관함으로 있으면 그 플레이어 자신의 그림은 그리지 않는다(두 번 그리지 않음). 다음 캐릭터로 살아나면 다시 그린다. 지름길: 이전 사망의 시체도 같은 플레이어로 센다.
- HUD: 가까운 후보가 시체이면 "시체 조사 [키]: 시체". 열린 보관함이 시체이면 머리줄에 "넣기 [키]"가 없다(서버는 계속 `body_no_put`으로 거부한다). 거부 사유 `body_no_put`은 "넣기 거부: 시체에는 넣을 수 없습니다".

**테스트**: `tests/unit/body_container_test.gd`(규칙), `tests/unit/body_owner_test.gd`(플레이어·좀비·NPC 출신 시체, 수명, 셀 해제·복구, 실제 파일 저장 → 재시작 → 불러오기, 플레이어였던 좀비 시체의 입은 모습과 꺼낸 뒤·재시작 뒤), `tests/unit/npc_health_test.gd`(NPC 시체), `tests/unit/container_net_state_test.gd`(행 검증·위조 시체), `tests/unit/container_presentation_test.gd`(표식 없음, `BodyVisuals`, 안내 문구), `tests/integration/body_net_test.gd`(ENet 서버 + 클라이언트 3: 늦게 들어온 사람도 시체와 공개 외형을 봄, 넣기 거부·위조 요청, 같은 묶음을 둘이 꺼내면 한 명만, 좀비 시체 행), `tests/integration/permanent_death_net_test.gd`(시체 기준의 영구 사망·재접속·재시작), `tests/integration/player_zombie_detail_net_test.gd::test_a_cap_taken_out_of_a_turned_survivors_corpse_leaves_its_drawn_body`(실제 ClientView에서 꺼낸 모자가 죽은 좀비 그림에서 빠지고 한 번만 다시 적용, 늦게 들어온 사람도 모자 없는 행).
