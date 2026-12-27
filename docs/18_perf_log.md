# 18. 성능 측정 기록

같은 조건의 고정 시드 스트레스 벤치 결과를 실행 순서대로 덧붙인다. 서버 tick은 `중앙값 / p95 / 최댓값`(ms), 함수는 `중앙값/p95 ms 및 전체 tick 시간 점유율`, 클라이언트는 `평균 FPS / 1% low FPS`다. 1% low는 가장 느린 1% 프레임의 평균 프레임 시간을 FPS로 환산한다. headless 실행은 렌더 루프 수치가 있어도 GPU 측정으로 기록하지 않는다. 달성 서버 tick/s는 고정 delta를 기다리지 않고 같은 tick들을 연속 실행한 처리량이다.

| 날짜 | git commit | 머신/렌더러 | seed와 개수(P/Z/I) | 서버 tick ms (median/p95/max) | 상위 3 함수 | 클라이언트 FPS (avg/1% low) | 달성 서버 tick/s | 최종 digest |
|---|---|---|---|---|---|---|---:|---|
| 2026-11-19 | 84e271f | Windows; AMD Ryzen 7 3700X 8-Core Processor; headless; GPU not measured (headless) | seed 424242; P4/Z64/I256; 구조물 370/보관함 21 | 3.099 / 4.663 / 10.801 | zombie 2.456/3.530ms 77.2%; survival 0.268/0.428ms 8.9%; movement 0.103/0.161ms 3.4% | N/A (headless, GPU 미측정) | 303.9 | `578edfd59fb732a05d81c8d6998af4d4905dc4b952fdf16fe4af488c7d7a21b0` |
| 2026-11-19 | 84e271f | Windows; AMD Ryzen 7 3700X 8-Core Processor; Windows; NVIDIA GeForce RTX 2060 | seed 424242; P4/Z64/I256; 구조물 370/보관함 21 | 3.000 / 4.545 / 11.558 | zombie 2.392/3.514ms 77.4%; survival 0.265/0.411ms 8.8%; movement 0.101/0.156ms 3.4% | 164.93 / 75.40 | 309.2 | `578edfd59fb732a05d81c8d6998af4d4905dc4b952fdf16fe4af488c7d7a21b0` |
| 2026-11-19 | 84e271f | Windows; AMD Ryzen 7 3700X 8-Core Processor; Windows; NVIDIA GeForce RTX 2060 | seed 424242; P4/Z64/I256; 구조물 370/보관함 21 | 3.154 / 5.222 / 10.852 | zombie 2.495/3.973ms 77.5%; survival 0.272/0.442ms 8.8%; movement 0.105/0.180ms 3.4% | 164.85 / 68.56 | 292.0 | `578edfd59fb732a05d81c8d6998af4d4905dc4b952fdf16fe4af488c7d7a21b0` |
| 2026-11-19 | 8c1049c | Windows; AMD Ryzen 7 3700X 8-Core Processor; Windows; NVIDIA GeForce RTX 2060 | seed 424242; P4/Z64/I256; 구조물 370/보관함 21 | 2.983 / 4.711 / 12.139 | zombie 2.386/3.700ms 77.7%; survival 0.265/0.428ms 8.8%; movement 0.100/0.163ms 3.4% | 164.99 / 101.59 | 308.9 | `578edfd59fb732a05d81c8d6998af4d4905dc4b952fdf16fe4af488c7d7a21b0` |

## 실사 좀비 다수 표시 (people-link-6, 2026-12-21)

`perf_bench.sh`의 장면(좀비 상한 64, 대부분 벽 뒤 추격)으로는 "화면 안 N마리"를 만들 수 없어 임시 스크립트(build/people6/perf_ring.gd, 커밋 안 함)로 쟀다. 7f4f535, Windows; AMD Ryzen 7 3700X; NVIDIA GeForce RTX 2060; Vulkan Forward+; 실제 창 1600×900; 수직 동기화 끔. 한 프로세스에 실제 서버(ENet)와 게임 클라이언트, 개발 맵 원점 관찰자 앞에 서 있는(idle 클립) 일반 좀비를 10열 격자로 세워 모두 시야 안. 예열 뒤 10초, 같은 조건 2회. 값은 `1회 / 2회`, 드로콜·삼각형 등은 프레임별 중앙값(두 회 같음). 조건 전체와 화면 확인은 [notes/people-link-6.md](../notes/people-link-6.md).

| 세트 | 좀비 | 평균 FPS | 1% low FPS | 프레임 중앙값 ms | 드로콜 | 삼각형 등 |
|---|---:|---|---|---|---:|---:|
| realpilot | 0 | 809.0 / 801.9 | 425.2 / 433.2 | 1.22 / 1.23 | 311 | 33,069 |
| realpilot | 10 | 525.9 / 554.1 | 225.6 / 283.0 | 1.66 / 1.62 | 619 | 218,429 |
| realpilot | 25 | 305.1 / 302.4 | 177.3 / 179.1 | 3.00 / 3.04 | 1,075 | 462,173 |
| realpilot | 50 | 164.9 / 166.5 | 108.5 / 105.3 | 5.89 / 5.77 | 1,638 | 733,209 |
| realpilot | 100 | 79.7 / 83.3 | 39.7 / 57.4 | 11.79 / 11.71 | 2,689 | 1,162,330 |
| style_a | 0 | 798.9 / 802.2 | 385.1 / 386.4 | 1.21 / 1.21 | 361 | 27,472 |
| style_a | 10 | 728.8 / 767.5 | 289.9 / 364.0 | 1.25 / 1.25 | 393 | 130,464 |
| style_a | 25 | 714.4 / 717.4 | 323.5 / 326.6 | 1.29 / 1.30 | 438 | 250,113 |
| style_a | 50 | 593.6 / 594.5 | 253.2 / 262.0 | 1.49 / 1.50 | 503 | 422,372 |
| style_a | 100 | 383.6 / 390.8 | 161.3 / 161.5 | 2.30 / 2.25 | 633 | 623,247 |

- 100마리 1회의 렌더 시간: realpilot CPU 4.71ms·GPU 3.29ms(프레임 중앙값 11.81ms), style_a 0.74·0.99ms(2.29ms). 나머지 시간의 내역은 나누지 않았다.
- 같은 날 `ZSS_PERF_ACTOR_SET=realpilot|style_a tools/perf_bench.sh`(기본 조건 P4/Z64/I256, 각 2회): 클라이언트 평균/1% low FPS가 realpilot 60.00/22.52·59.96/22.27(드로콜 1252·1084), style_a 66.44/37.40·66.43/40.13(드로콜 590·591). 두 세트 모두 프레임 중앙값 15.07ms라 화면 갱신에 묶인 값이며(사용자 설정 기본값 수직 동기화 켬) 평균 FPS로는 비교하지 않는다. 서버 tick 중앙값 3.51~3.62ms. 자동으로 덧붙는 4행은 이 문단으로 대신했다.

## 실제 게임 화면 (survivor-preload, 2026-12-27)

임시 스크립트(`build/hands/game_cost.gd`, `hitch.gd`, 커밋 안 함). Windows; AMD Ryzen 7 3700X; NVIDIA GeForce RTX 2060; Vulkan Forward+; 실제 창 1600×900; 수직 동기화 끔; 서버와 창 하나를 따로 띄움; 맵 `procedural`의 시작 지점, 새 옷 모델 플레이어 4명, 좀비는 `style_a`. 재는 동안 다른 프로젝트의 Unity가 돌아 CPU 54~96%였다. 조건과 해석은 [notes/survivor-preload.md](../notes/survivor-preload.md).

| 20m 안의 좀비 | GPU ms(중앙값) | 드로콜 | 삼각형 등 | 프레임 중앙값 ms(참고만) |
|---:|---:|---:|---:|---:|
| 24 | 1.20 | 674 | 892,384 | 9.07 |
| 52 | 1.43 / 1.48 | 775 / 776 | 1,452,011 / 1,454,376 | 11.32 / 26.62 |

| 멈춤(그 순간의 한 프레임, 1회씩) | 고치기 전 ms | 고친 뒤 ms |
|---|---:|---:|
| 다른 성별의 사람이 처음 나타남 | 740 | 16 |
| 게임에 들어가 자기 캐릭터가 처음 보임 | 1,342 | 682 |

## NPC 단계 측정 (P4-Z)

`tests/unit/npc_measure_test.gd`의 결과를 실행 순서대로 덧붙인다. 전용 서버와 같은 조립(개발 맵, 좀비 0, 플레이어 1), 달력 05:30~08:30을 60Hz 27000틱으로 잰 NPC 단계(스케줄러 + 결정 + 위협 센서 + 실행기 + 행동) 시간이다. "반복 최악"은 같은 실행을 세 번 돌려 틱마다 가장 작은 값을 남긴 것의 최악이다(25명만). 조건과 원인 분석은 docs/15 §17.10.

| 날짜 | git commit | 머신 | NPC 수 | NPC 단계 ms (median/p99/max) | 반복 최악 ms | 서버 틱 전체 ms (median/max) | NPC 문서 생성 ms | 비고 |
|---|---|---|---:|---|---:|---|---:|---|
| 2026-11-19 | 60e131b+P4-Z | Windows; AMD Ryzen 7 3700X; headless | 5 | 0.076 / 0.408 / 1.323 | - | 0.345 / 2.207 | 0.381 | 결정 1169, 검색 22 |
| 2026-11-19 | 60e131b+P4-Z | 같음 | 25 | 0.312 / 1.265 / 5.584 (3회: max 5.6·2.7·2.7) | 1.949 | 0.595 / 5.960 | 2.079 | 결정 6352, 검색 631, 경로 노드 약 0.1ms |
| 2026-11-19 | 60e131b+P4-Z | 같음 | 50 | 0.623 / 2.144 / 4.001 | - | 0.918 / 4.575 | 4.475 | 결정 12830, 검색 1420. 앞선 실행에서 29.9ms 1회(재현 안 됨) |
| 2026-11-20 | 43ea469 | Windows; AMD Ryzen 7 3700X 8-Core Processor; headless; GPU not measured (headless) | seed 424242; P4/Z64/I256; 구조물 370/보관함 21 | 3.054 / 4.364 / 10.972 | zombie 2.401/3.313ms 76.9%; survival 0.268/0.360ms 8.7%; movement 0.106/0.148ms 3.5% | N/A (headless GPU 미측정; loop 144.89 / 89.48) | 313.6 | `ffc8cfbf6b7c441b74df52c2b534af7e123dfe096c68695ed5ef78f1d0cd2658` |
| 2026-12-04 | e103752 | Windows; AMD Ryzen 7 3700X 8-Core Processor; Windows; NVIDIA GeForce RTX 2060 | seed 424242; P4/Z64/I256; 구조물 370/보관함 21; 맵 procedural | 4.243 / 6.759 / 14.541 | zombie 2.749/4.682ms 65.4%; status 0.466/0.752ms 11.8%; survival 0.342/0.549ms 8.7% | 164.98 / 87.90 (프레임 중앙값 6.02ms, 드로콜 986, 물체 1708, 삼각형 등 862387) | 220.6 | `ffc8cfbf6b7c441b74df52c2b534af7e123dfe096c68695ed5ef78f1d0cd2658` |
| 2026-12-04 | e103752 | Windows; AMD Ryzen 7 3700X 8-Core Processor; Windows; NVIDIA GeForce RTX 2060 | seed 424242; P4/Z64/I256; 구조물 19737/보관함 785; 맵 busan_namgu | 8.059 / 10.932 / 248.451 | procedural_map 3.622/5.034ms 41.4%; zombie 2.720/4.298ms 31.2%; save_request 0.000/0.000ms 7.4% | 163.90 / 72.47 (프레임 중앙값 5.85ms, 드로콜 1160, 물체 1880, 삼각형 등 399350) | 109.9 | `57c3a18875fc6d82eb5c0da49547e411c84fa70d60840333cd107e64c1140961` |
