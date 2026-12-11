# f2-running-zombie: 달리는 좀비 (F-2)

## 사용자 결정

- 2026-11-20 FD-2 "15%, 5.5m/s (Recommended)": 생성의 15%, 5.5m/s, 체력은 일반의 80%.
- 2026-12-11 다음 기능으로 "F-2 달리는 좀비 (Recommended)".
- 2026-12-11 5.5m/s를 쓰는 때: "모든 상태에서 빠르게".
- 2026-12-11 플레이어·NPC가 변한 좀비: "같은 15% (Recommended)".
- 2026-12-11 계획: "그대로 진행 (Recommended)". 색·자세는 에이전트가 임시로 정하고, 병합은 사용자가 그림을 본 뒤.

## 한 일

- `ZombieTypeDefinition`(종류 ID, 생성 비율, 속도 배율, 체력 배율)과 `resources/definitions/zombie_types/normal.tres`·`runner.tres`. `ZombieSettings.types`가 목록이다. 목록이 비면 모두 일반(테스트의 `ZombieSettings.new()`는 그대로 일반만 만든다).
- `ZombieService`: 생길 때 종류를 정함(시드·ID 해시, 좀비 난수 순서는 그대로), 종류별 최대 체력·이동 속도, 저장 `type_id`, 스냅샷 행과 `zombie_spawned`에 `type`. 예전 저장은 일반, 모르는 종류는 첫 종류로 읽음.
- 네트워크: 좀비 행 6번째 값과 `zombie_spawned`·`zombie_entered`의 `type`, `PROTOCOL_VERSION` 27.
- 화면: `StyleAActor.set_runner`(재질 색 곱하기, 모델 앞으로 기울이기), `client_view.gd`가 종류를 보고 켠다.
- 문서: docs/02 §6.5, docs/09 §14.12, docs/15 §38.

## 확인하지 못한 것

- 2026-12-11 tools/check.sh: 1902 통과, 0 실패, 스모크 7개 통과, "resources still in use" 없음.
- 캡처: art/samples/zombies/f2_runner_front.png, f2_runner_side.png (부산 맵, 가짜 미러 좀비 2마리, 왼쪽/앞쪽이 달리는 좀비). 앞으로 숙인 자세는 보이지만, 겉모습 변형(옷)이 좀비마다 달라 붉은 색조는 구분이 약하다. 그림 승인은 사용자가 한다.
- phase3 문 시나리오에서 달리는 좀비가 문으로 들어오는지는 확인하지 않음(시험은 보통 좀비로 고정).
- 실제 플레이 손맛: 달리는 좀비(5.5m/s)가 뛰는 플레이어(4.0m/s)보다 빠름. 사용자가 해 보기 전엔 미확인.
- 캡슐 대체 모습에는 달리는 좀비 표시가 없음. 10Hz 스냅샷 사이 보간에서 빠른 좀비가 튀는지 미확인.
