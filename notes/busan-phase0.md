# busan-phase0 작업 메모

브랜치 `busan-phase0`, worktree `Project-ZSS-wt-busan`. 실제 부산 지도 Phase 0(용호동 수직 조각).
조사·설계 원본: `C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads/busan/plan.md`.

## 1. 사용자가 정한 것 (2026-11-30, 원문)

- "맵 배경을 부산으로 할 수 있나?"
- (가상 도시와 실제 지도 중) "실제 부산 지도"
- (용호동 스트리트 뷰 링크와 함께) "로드뷰 참고해 가게 이름들은 변형해서 지어도 돼"
- 구역: "처음에는 남구 수영쪽, 나중에 점차 이어 붙이는 걸로 하자"
- 성능: "일단 그래픽 부담 없이 만들어봐"

## 2. 아직 사용자가 답하지 않은 것 (임시 기본값, 모두 [사용자 확인 필요])

| 항목 | 임시 기본값 | 바꾸는 곳 |
|---|---|---|
| 건물 자료 | B2: OSM 도로·아파트·해안선 + 우리 생성기가 도로 사이를 빌라·상가로 채움. 로그인 자료 없음 | 변환기 `tools/busan/` (필지 규칙), 팩 다시 굽기 |
| 언덕 | H1: 보이는 높이만. 서버 규칙은 평면. 옹벽·급경사는 막힌 변, 계단은 통로 타일 | `BusanMapSettings.height_scale`, `wall_step_cm` |
| ODbL | 크레딧에 출처 문구. 변환 스크립트는 저장소 `tools/busan/`, 중간 자료는 downloads 폴더 `busan/intermediate/`. 공개 배포 없음 | `CREDITS.md`, 타이틀 화면 문구 |
| Phase 0 중심 | 35.1135N, 129.1105E (용호동), 500m(10×10셀) | `tools/busan/regions.json` |
| 월드 원점 | 후보 A 창 중심 35.1200N, 129.1050E = 월드 (0,0). +X 동, +Z 남 | `tools/busan/regions.json` `projection` (한번 배포하면 못 바꿈) |
| 기본 맵 | 절차 생성 맵 그대로. 부산은 설정·서버 옵션으로 켬 | `data/tuning/busan_map_settings.tres` `enabled`, 서버 `--map=busan_namgu` |
| 스폰 | 조각 안 도로 타일 한 곳(팩의 `spawns` 첫 번째) | 팩 `spawns` |
| 높이 배율 | 1.0배 | `BusanMapSettings.height_scale` |

## 3. 설계 요약 (2026-11-30, 에이전트 결정)

### 3.1 이어 붙일 수 있는 구조

- **전역 투영 고정**: `equirect_v1`, 원점 lat0 35.1200, lon0 129.1050, R 6378137m.
  `x = (lon-lon0)·cos(lat0)·R·π/180`, `z = -(lat-lat0)·R·π/180`. 타일 1m, 셀 50m. 셀 `(cx,cz)`는 전역 번호이고 구역을 더해도 바뀌지 않는다.
- **구역 팩**: 구역 하나가 파일 하나(`data/maps/busan/<region_id>.lhmap`). `data/maps/busan/index.json`이 구역 목록(id, 파일, content_version, sha256, 셀 범위, default 여부)을 가진다.
- 구역을 더하는 것 = 팩 파일 하나와 색인 한 줄 추가. 이미 있는 팩의 바이트(sha256)는 바뀌지 않는다. 구역끼리 셀이 겹치지 않는다.
- 월드 문서는 그 월드가 쓰는 `map_id`와 구역 목록(id, content_version, sha256)을 적는다. 불러올 때 지금 팩 목록이 그 목록을 **포함**하고 sha256이 같아야 한다(다르면 시작 거절). 새 구역은 목록에 덧붙는다. 예전에 "빈 땅"이던 셀은 기록이 없으므로 새 구역 내용이 그대로 들어온다.
- 어느 구역에도 없는 셀은 "빈 셀"(아무것도 없음, 걸어 들어갈 수 없음). 구역 바깥 경계 변은 막힌 변이다. 이웃 구역이 생기면 그 변이 열린다(계산값이라 저장에 없다).
- Phase 0 구역: `namgu_yongho_p0`, 셀 x 5..14, z 9..18 (월드 250..750m, 450..950m). 중심 (500, 700) 근처.
- 두 번째 구역(선택, 기본 꺼짐): `namgu_yongho_south`, 셀 x 9..14, z 19..39. 용호동 남쪽에서 백운포 해안까지. "이어 붙이기"와 바다 가면을 실제로 검증하려는 용도. 기본 구역 목록에는 넣지 않는다.

### 3.2 팩 형식 `LHMP` v1 (이진, little-endian)

```
bytes 0..3   "LHMP"
u16          format_version = 1
u16          0 (reserved)
u32          header_len
header_len   UTF-8 JSON (아래)
이후 섹션 반복: 4바이트 태그, u32 길이, 내용. 순서 고정: HGT1, CELL, TILE, BLDG, LOTS
```

헤더 JSON (키 순서 고정, 변환기가 직접 문자열을 만든다):
```
{"map_id":"busan_namgu","region_id":"namgu_yongho_p0","content_version":1,
 "projection":{"kind":"equirect_v1","lat0":35.12,"lon0":129.105,"radius_m":6378137},
 "cell_size_m":50,"tile_m":1,
 "cell_min":[5,9],"cell_max":[14,18],      // 걸어 다니는 셀(양끝 포함)
 "margin_cells":4,                          // 배경 띠: 높이·타일만 있고 건물·필지 없음, 못 들어감
 "height":{"lattice_m":5,"unit":"cm","origin_tile":[50,250],"size":[181,181]},
 "spawns":[[tx,tz],...],                    // 도로 타일, 최소 1개
 "sources":[{"file":"A_roads_etc.json","sha256":"...","license":"ODbL 1.0"},...],
 "counts":{"cells":100,"buildings":N,"lots":M}}
```

- `HGT1`: `size.x × size.y`개의 u16(센티미터, 해수면 0 미만은 0). 행 우선: `index = ix + iz*size.x`. 격자점 `(ix,iz)`의 월드 타일 좌표는 `origin_tile + (ix,iz)*lattice_m`. 범위는 구역 + margin 전체.
- `CELL`: u32 개수, 그 뒤 셀마다 `i16 cx, i16 cz, u8 flags, u8 0, u32 offset, u32 length` (14바이트). `(cz, cx)` 오름차순. flags: bit0 걸어 다니는 셀, bit1 전부 물, bit2 배경 띠. 구역 + margin의 모든 셀이 들어간다.
- `TILE`: 셀별 RLE를 이어 붙인 것. 셀 하나 = 2500타일(`x + z*50`)을 `(u8 count 1..255, u8 value)` 쌍으로. offset·length는 TILE 섹션 내용 기준.
- 타일 바이트:
  - bit 0-2 표면: 0 GROUND, 1 ROAD_MAJOR(trunk/primary/secondary), 2 ROAD_MINOR(tertiary/residential/unclassified), 3 ALLEY(service/living_street), 4 FOOTPATH(footway/path/pedestrian/track/cycleway), 5 STEPS, 6 SAND, 7 PAVED(부두·광장 콘크리트)
  - bit 3-4 물: 0 LAND, 1 WATER, 2 BRIDGE
  - bit 5 숲(나무 후보), bit 6 풀밭·공원, bit 7 예약(0)
- `BLDG` (실제 건물): u32 개수, 건물마다 16바이트 `i32 x, i32 z (가장 작은 전역 타일), u8 w, u8 d, u8 kind, u8 levels, u8 sides_mask, u8 0, u16 0`. `(z, x)` 오름차순. kind: 0 apartment, 1 house, 2 villa(residential), 3 commercial/retail, 4 school, 5 church, 6 warehouse/industrial, 7 기타. sides_mask: 길 쪽 변(bit0 -Z, bit1 +X, bit2 +Z, bit3 -X; `StructureGrid` 회전 번호와 같다). w, d는 4..80. 셀 경계를 넘을 수 있다. 서로 겹치지 않고 1타일 이상 떨어져 있고, 도로(1,2)·물 타일을 밟지 않는다.
- `LOTS` (생성기가 채울 필지): u32 개수, 필지마다 12바이트 `i32 x, i32 z, u8 w, u8 d, u8 zone, u8 sides_mask`. `(cz, cx, z, x)` 오름차순. zone: 0 VILLA, 1 DETACHED, 2 COMMERCIAL. 필지는 한 셀 안에 있고 셀 경계에서 1타일 이상 떨어져 있다. 도로·물·실제 건물(1타일 여유)·숲·급경사(35% 초과)를 밟지 않는다.

팩 지문 = 파일 전체의 sha256. `index.json`에 적고 읽을 때 확인한다.

### 3.3 엔진 쪽

- **E1**: `BusanMapGenerator extends ProceduralMapGenerator`. 소비자(NPC 집·수색·이주, 좀비, 클라이언트 지형, 장식)는 타입을 그대로 쓰고, 만드는 곳 두 군데(`ProceduralMapService.generator()`, `ClientTerrain._build()`)만 맵 종류로 갈린다.
- 건물 id는 지금 형식(`gen_<cx>_<cz>_<n>`)을 그대로 쓴다. 한 건물은 "가장 작은 타일이 있는 셀"이 주인이다. `plan.buildings`에는 주인 셀에서만 나온다(지붕·NPC 집이 한 번만 본다).
- **E3**: 서버가 실제로 놓는 조각은 `plan.placed_buildings()`로 받는다. 셀 경계를 넘는 건물은 각 셀이 "자기 타일에 속한 조각만 가진 부분"(`BusanBuildingPart`)을 놓는다.
- **E6(H1)**: `BusanCellTerrain extends ProceduralCellTerrain`이 타일 표면, 51×51 높이 격자(cm), 건물 대지(pad) 표시, 막힌 변(옹벽·구역 경계)을 가진다. 서버와 클라이언트가 같은 계산을 한다. 클라이언트는 `GroundHeight`(표시 전용 높이 조회)로 사람·좀비·구조물·소품의 y를 맞춘다.
- 건물 대지: 건물 발자국의 격자점을 "문 앞 높이" 하나로 평평하게 만든다. 이웃 타일과 높이 차가 `wall_step_cm` 이상인 변은 막힌 변(옹벽)이다. 문 앞 변은 막지 않는다.
- 계단: OSM `highway=steps` + 변환기가 경사 20% 넘는 보행로(FOOTPATH)를 STEPS로 바꾼 타일. 지나갈 수 있고, 계단 타일끼리·계단과 길 사이 변은 옹벽 규칙에서 뺀다.
- 그림: 임시. 땅은 셀당 메시 하나 + 50×50 색 텍스처 하나. 계단·고층 껍데기·간판은 상자와 `Label3D`. realenv 작업 파일은 고치지 않고, `terrain_visuals.gd` 등에는 한두 줄짜리 연결만 넣는다.

## 4. 진행 기록

(아래에 날짜와 함께 덧붙인다)

### 2026-11-30 엔진 쪽(도메인·서버·클라이언트 지형 설명·테스트) 구현 중 정한 것 (에이전트 결정)

- **§3.2 CELL 행 길이는 14바이트다.** 본문은 "12바이트"라고 적었지만 필드 목록(`i16, i16, u8, u8, u32, u32`)의 합은 14다. 변환기(`tools/busan/lib/pack.mjs`)와 엔진 읽기(`BusanMapPack.CELL_ROW_BYTES`), 테스트용 쓰기(`tests/framework/busan_test_packs.gd`)가 모두 필드 목록을 따른다.
- **index.json 형식**: `{map_id, format_version, regions: [{id, file, content_version, sha256, cell_min, cell_max, default}]}`. 다른 키(`projection`, `attribution`, `margin_cells`)는 읽지 않는다.
- **옹벽(높이 차 막힌 변)과 건물 벽이 같은 변에 선다.** 지금 `BuildingService`는 정적 막힌 변 위에 구조물을 놓지 못하게 했다(`blocked_by_terrain`). 그래서 `set_static_blockers`에 네 번째 인자 `buildable_edge_keys`를 더했다: 막기는 똑같이 막지만 그 위에 구조물을 놓을 수 있는 변. 옹벽 변만 여기에 들어간다(물가·구역 경계·급경사·나무는 그대로 못 놓는다). 벽을 철거해도 옹벽은 남는다.
- **건물 대지 표시(`pad`)는 발자국 사각형 전체**다. 벽이 서는 변은 대지 타일과 바깥 타일 사이라서, 옹벽 변은 사실상 건물 바깥 벽 자리와 겹친다. 문(첫 문과 추가 문) 자리는 뺀다.
- **셀 경계를 넘는 건물의 보관함 키는 건물 전체의 것**을 쓴다(`procedural/<건물 id>/<전체에서의 순번>`). 부분마다 다른 id를 주지 않았다. NPC 집·수색 코드가 이 키로 보관함을 찾기 때문이다. `BusanBuildingPart.placed_container_indices()`가 그 셀에 선 보관함의 순번만 준다.
- **빼는 실제 건물**: 자기 구역의 걸어 다니는 셀 안쪽으로 1타일 여유가 없는 것, 1타일 안에 물·다리 타일이 있는 것, 어떤 원형으로도 "모든 바닥이 바깥문에서 닿는" 배치가 안 나오는 것. 다른 구역이 있고 없고와 무관하게 정해지므로 구역을 더해도 기존 셀이 바뀌지 않는다.
- **원형 고르기**: 팩 kind마다 원형 목록을 `BusanMapSettings`에 둔다. 사각형에 맞는 것 가운데 하나를 건물 자체의 난수로 고르고, 팩의 사각형 그대로 시도한 뒤 안 되면 그 원형의 최대 크기로 가운데에 줄인다. 그래도 안 되면 `fallback_archetypes`.
- **셀 기록의 generator_version**: 부산 셀은 `1000000 + 구역 content_version`(`BusanMapGenerator.CELL_VERSION_BASE`). 절차 생성 버전(1~3)과 겹치지 않는다. 부산 월드는 legacy 셀 목록을 만들지 않는다.
- **높이 격자의 출처**: 격자점에 닿는 셀들 가운데 "월드의 구역 순서에서 가장 앞선 구역"의 팩 값을 쓴다. 나중에 붙은 구역이 앞 구역 경계의 높이를 바꾸지 않는다.
- **좀비**: 표면 1~4(큰길·작은길·골목·보행로)이고 물·다리가 아니고 건물 발자국이 아닌 타일에만. 수는 절차 생성 마을 설정(`town_zombies_per_cell_max`, `town_zombie_percent`) 그대로.
- **NPC**: 시작 마을(dev_test_map)은 부산 월드에 놓지 않는다. 명단 NPC는 `NpcHomePicker`가 구역의 생성 건물에 한 명씩 넣는다. 집을 못 얻은 NPC는 놓지 않고 다음 시작 때 다시 시도한다.
- **새 부산 월드에는 개발용 아이템·개발용 좀비(원점 둘레)를 넣지 않는다**(`GameBootstrap`). 원점은 구운 영역 밖이다.
- **가게 이름**: `resources/definitions/busan/busan_name_table.tres`(앞말 60, 업종 48, 가상 체인 9, 금지어 77). 테스트가 만들 수 있는 이름 전부를 금지어와 대조한다. 처음 표에서 "해맞이마트", "달맞이마트"가 금지어 "이마트"에 걸려 앞말을 "해오름", "달무리"로 바꿨다. 상표 검색은 아직 하지 않았다 [사용자 확인 필요].

### 2026-11-30 변환기(`tools/busan/`) 결과

- 팩 두 개를 구웠다. `namgu_yongho_p0`(142,241바이트, sha256 `8ac4e973…18ca4`, 걷는 셀 100 + 배경 224, 실제 건물 32, 필지 893, 높이 7.45~137.32m, 물 없음), `namgu_yongho_south`(165,449바이트, sha256 `34e0800d…3c11`, 걷는 셀 126, 물 타일 86,203, 기본 꺼짐).
- `node tools/busan/selftest.mjs`: 18,615개 검사 통과, 두 번 구워 바이트가 같다(한 PC, node v26.13.0에서만 확인).
- 중간 자료(ODbL 파생 DB)는 저장소 밖 `Project-ZSS-downloads/busan/intermediate/<region_id>/`.
- 알려진 약점: 관계(relation) 도형 없음, 고가도로를 땅 높이로 그림, 건물은 사각형 하나, 필지가 풀밭 비트 위에도 놓임, 필지가 셀 경계를 못 넘어 50m 격자 틈이 보임.

### 2026-11-30 사용자 추가 지시 (조정자 전달, 아직 반영 안 함)

- 건물 자료: 사용자가 브이월드에 로그인해 내려받음, 승인 원문 "그렇게 해". `Project-ZSS-downloads/busan/vworld_buildings/busan_gis_buildings_20261109.zip`(GIS건물통합정보, 부산 전체, 기준일 2026-11-09, SHP `AL_D010_26_20261109`, 좌표계는 EPSG:5186로 추정 — .prj로 확인할 것), `column_definitions.xlsx`. 라이선스 CC BY("건물 데이터: 국토교통부 GIS건물통합정보(브이월드), CC BY").
  → 건물은 **전부 브이월드, OSM 건물은 쓰지 않음**(B1). 층수·용도 속성으로 높이·종류·전리품. 생성기 채움은 자료가 없는 블록의 대비책으로만.
- 아파트 규칙, 사용자 원문: "아파트 같은 경우는 2,3,4 층정도만 구현하고 나머지는 계단이 물건으로 막혀있는 식으로 하거나 아니면 입구부터 막혀있는 식으로 조절해"
  → 높은 건물은 1층 + 2~4층까지만 들어감. 그 위는 계단을 가구 더미로 막음. 일부 아파트는 1층 입구부터 막힘. 건물마다 팩에서 결정적으로 고르고 비율은 임시값. 위층은 겉모습만.
- 사용량 상한, 사용자 원문: "사용량 85퍼 까지만 작업해" → 여기서 멈추고 인계한다.

## 5. 인계 (2026-11-30, 작업 중단 시점)

### 끝난 것 (커밋됨, 테스트 통과)
- 팩 형식 `LHMP` v1, 변환기(node), 구운 팩 2개와 `index.json`.
- 엔진: `scripts/domain/map_content/busan/`(팩 읽기, 색인, 구역 묶음, `BusanMapGenerator`, 셀 경계 넘는 건물, 높이·옹벽·계단·구역 경계 막힌 변, 가게 이름), 서버 맵 종류 선택(`--map=busan_namgu`, `--map-regions=`, `busan_map_settings.tres`), 월드 문서의 `map_id`·구역 목록, 구역 덧붙이기, 스폰, 클라이언트 지형 설명(키 9개), `PROTOCOL_VERSION` 25, export 필터.
- 테스트: `busan_` 55개 통과(조정자가 다시 돌려 확인). 엔진 에이전트 보고로는 p0 254개, p1 1423개 통과.

### 안 한 것
- **화면(E6 그림 쪽 전부)**: 높이 있는 땅 메시, 도로 타일 그리기, 계단·옹벽 상자, 고층 껍데기, 간판 `Label3D`, 사람·좀비·구조물의 y 맞춤(`GroundHeight`). 지금 클라이언트로 부산 월드에 들어가면 평평한 땅에 건물만 보일 것이다(실행해 보지 않음).
- 브이월드 건물 자료 반영(B1), 아파트 2~4층 규칙.
- GPU 측정, 스크린샷 5장(`art/samples/busan/`), `tools/check.sh` 두 번(시작하지 않음), 스모크 테스트.
- 문서: docs/03, docs/09(§15.x, 프로토콜 줄), 타이틀 화면 출처 문구. docs/00 ADR-030과 docs/15 §35(main의 능력치 절이 §34를 써서 2026-12-03에 번호를 옮김), `CREDITS.md`는 짧게 적었다.

### 다음 순서
1. 변환기에 브이월드 SHP 읽기 추가(node, 의존성 없이 shp/dbf 직접 읽기, EPSG:5186 → 위경도 → `equirect_v1`). BLDG를 브이월드에서만 만들고 `sources`·`index.json` attribution에 CC BY 문구 추가. 팩이 바뀌므로 `content_version`을 올릴지(지금 배포된 월드는 없음) 정한다. BLDG 16바이트의 남는 3바이트에 용도 코드·지하층·"출입 규칙"을 넣을 수 있다(형식 v1 유지 가능, 읽는 쪽은 지금 0을 요구하는지 `BusanMapPack`에서 확인).
2. 아파트 규칙: 팩 건물마다 해시로 `입구 막힘 / 4층까지` 결정(비율은 docs/15에 PROVISIONAL). 다층 출입 자체가 아직 엔진에 없다(F-11). Phase 0에서는 "1층만 들어감 + 계단 자리에 가구 더미 + 일부는 바깥문을 막힌 문으로"가 가장 작은 구현이다.
3. 화면 에이전트: 새 파일 `scripts/presentation/busan_terrain_visuals.gd` 중심, `terrain_visuals.gd` 등 realenv가 고치는 파일에는 한두 줄 연결만. API는 엔진 에이전트 보고의 `height_at / tile_height_m / surface_at / sign_of / levels_of`와 `BusanCellTerrain` 필드.
4. 측정(docs/18 방식 `tools/perf_bench.sh`), 스크린샷, docs/03·09, 공유 잠금 아래 `tools/check.sh` 두 번.

### 확인 못 한 것
- export 빌드에서 팩 읽기, 실제 클라이언트 화면, 좀비 경로 한도(60m·2048노드)가 실제 골목에서 충분한지, 경계 넘는 건물에 사는 NPC, 상표 검색, 다른 PC에서의 변환기 바이트 일치.
- 엔진 에이전트가 `user://busan_try_saves`에 시험용 저장을 남겼다(지우지 못함).
