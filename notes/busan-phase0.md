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

### 2026-12-03 2단계: 브이월드 건물 반영 (에이전트 결정)

사용자 원문: "실제 부산 지도", (브이월드 승인) "그렇게 해", "일단 그래픽 부담 없이 만들어봐".

- **자료**: `AL_D010_26_20261109.shp/.dbf/.prj/.cpg`(부산 전체 472,608건). `.cpg`는 `EUC-KR`. `.prj`는 `Korea_2000_Korea_Central_Belt_2010`(GRS80, 중앙자오선 127, 원점위도 38, 축척 1.0, 가산 200000/600000) = **EPSG:5186**. 추정이 아니라 `.prj`를 읽어 확인했다.
- **읽기**: python·npm 없이 node로 직접 읽는다. `tools/busan/lib/shapefile.mjs`(shp 폴리곤·dbf), `lib/tm.mjs`(`.prj` 해석, 횡단 메르카토르 정·역변환, Krüger 급수 4차), `lib/vworld.mjs`(창 안의 건물만 뽑아 `<downloads>/busan/intermediate/vworld_buildings_extract.json`에 둠, 797KB, 2,382건. 저장소에는 넣지 않는다).
- **좌표 검증**: (1) selftest에서 Krüger 식과 Snyder 식을 서로 대조, 정변환→역변환 왕복. (2) `tools/busan/check_vworld_alignment.mjs`: 변환한 건물이 OSM 차도 위에 놓이는 넓이 비율을 x·z로 밀어 가며 잼. 그대로 0.60%, 가장 작은 값은 (0, −2)m에서 0.43%. (3) OSM 건물 13채와 짝지은 중심 차이 중앙값 x 1.67m, z 2.78m. → 1타일(1m) 격자에서 2~3m 안으로 맞는다. Korea 2000과 WGS84를 같은 것으로 보았다(따로 검증하지 않음, 차이는 1m보다 작다고 알려져 있음 — 추정).
- **건물은 브이월드에서만**: 변환기 입력에서 OSM 건물(`A_buildings.json`)을 뺐다. OSM은 도로·물·숲·높이 창에만 쓴다. `check_vworld_alignment.mjs`만 검증용으로 OSM 건물을 읽는다.
- **속성 → 종류** (`kindOfUse`, 부산 파일의 A8은 묶음 코드 01000, 02000…만 있다): 01 단독 → 층수 3 이상이면 빌라, 아니면 주택. 02 공동 → 5층 이상이면 아파트, 아니면 빌라. 03·04·05·07·09·13~16·27 → 상가, 042xx와 06 → 교회, 10·11·12 → 학교, 17~22·30 → 창고, 코드 없음 → 150㎡ 미만이면 주택, 아니면 기타.
- **층수**: A26(지상층수). 없으면 높이(A16) ÷ 3m, 그것도 없으면 종류별 기본값(아파트 15, 주택 2, 빌라 4, 상가 4, 학교 4, 교회 2, 창고 1, 기타 3). 1~60으로 자름.
- **BLDG 16바이트의 남는 3바이트**: 13번 = 지하층수(0~15), 14~15번(u16) = 용도 코드(0~33999, 없으면 0). 형식 버전은 그대로 1(예전 팩은 그 자리가 0이라 그대로 읽힌다). 읽는 쪽: `BusanMapPack.building_basement_levels(index)`, `building_use_code(index)`.
- **사각형 규칙**: 폴리곤의 가장 작은 둘레 사각형을 축에 맞춘 타일 사각형으로. 구역 걷는 셀 가장자리에서 1타일 안쪽(`region_inset`). 차도뿐 아니라 골목·보행로·계단 타일도 덮지 않고(`buildings_keep_ways`), 물에서 1타일 떨어진다. 겹치면 넓은 쪽이 먼저. 4타일 미만이면 버린다.
- **LOTS(생성기 채움)**: 도로 급 1~3과 물로 나눈 블록 가운데 **브이월드 건물 외곽선이 하나도 없는 블록**에만 만든다. p0 0개(블록 64 중 58이 조사됨, 나머지는 필지 조건에 안 맞음), south 2개(56 중 38).
- **content_version 1 → 2**(두 구역 다). 이유: 건물 목록이 통째로 바뀌어 팩 sha256이 달라졌고, 저장된 월드는 sha256이 다르면 시작을 거절한다(BSN-08). 배포된 월드가 없으므로 옮기는 코드는 만들지 않았다.
- **결과** (`node tools/busan/selftest.mjs` 9174개 통과, 두 번 구워 바이트 동일):

| 구역 | 건물 | 아파트 | 주택 | 빌라 | 상가 | 학교 | 교회 | 창고 | 기타 | 필지 |
|---|---|---|---|---|---|---|---|---|---|---|
| namgu_yongho_p0 (139,743B, sha256 a0d4d7cb…) | 516 | 38 | 247 | 73 | 145 | 5 | 2 | 0 | 6 | 0 |
| namgu_yongho_south (156,808B, sha256 33b43f1f…) | 260 | 2 | 188 | 24 | 35 | 1 | 2 | 5 | 3 | 2 |

| 구역 | 1층 | 2층 | 3층 | 4층 | 5~9 | 10~19 | 20+ | 기본값 쓴 건물 |
|---|---|---|---|---|---|---|---|---|
| p0 | 91 | 278 | 61 | 34 | 48 | 3 | 1 | 69 |
| south | 116 | 108 | 17 | 14 | 5 | 0 | 0 | 적어 두지 않음 |

| 구역 | 구운 넓이 안 외곽선 | 중심이 걷는 셀 밖 | 넓이 없음(0.08㎡ 자리표시) | 4타일 미만 | 길·물·다른 건물과 충돌 | 남음(그중 줄여서 넣음) |
|---|---|---|---|---|---|---|
| p0 | 1611 | 1041 | 10 | 29 | 15 | 516 (105) |
| south | 662 | 355 | 10 | 25 | 12 | 260 (103) |

  "중심이 걷는 셀 밖"은 구운 넓이의 여백(이웃 구역 몫) 건물이라 잃은 것이 아니다. 엔진은 516·260채를 모두 짓는다(방이 안 맞아 빼는 건물 0).
- **출처 표기**: 팩 `sources`, `index.json` attribution, `CREDITS.md`, 첫 화면. 전용 타이틀 화면이 없어서 첫 화면인 캐릭터 만들기(`scenes/ui/character_creation_screen.tscn`)에 `MapCreditsLabel`(글자 11, 한 줄: OSM 문구 + "건물 데이터: 국토교통부 GIS건물통합정보(브이월드), CC BY")을 넣었다. 실제 화면은 띄워 보지 않았다.
- **성능 메모**(디버그 빌드, 헤드리스, 테스트의 경고일 뿐 실패 아님): 건물이 OSM 때보다 빽빽해져서 가장 빽빽한 셀 (13,13)의 구조물이 500 → 861개(한도 4000), 그 셀 올리고 짓기 149ms(목표 60), 셀 계획 중앙값 11.6ms(목표 4). 3단계 뒤 다시 잰 값은 252ms·23ms였는데 같은 실행에서 절차 생성 비교값도 38 → 90ms로 늘어, PC가 바쁠 때의 값이다(다른 작업이 함께 돌고 있었음). 조각당 비용은 부산 336us, 절차 생성 347us로 같다. GPU는 재지 않았다.

### 2026-12-03 3단계: 아파트 규칙 (에이전트 결정)

사용자 원문(2026-11-30): "아파트 같은 경우는 2,3,4 층정도만 구현하고 나머지는 계단이 물건으로 막혀있는 식으로 하거나 아니면 입구부터 막혀있는 식으로 조절해"

- **조사**: 엔진에 층 개념이 없다. `StructureGrid.Layer`는 `TILE / EDGE_LOW_X / EDGE_LOW_Z` 셋뿐이고 슬롯 키에 층이 없다. `StructureGrid`를 쓰는 스크립트 36개·테스트 34개. 이동(`resolve_movement_step`), 길 찾기(`GridPathFinder`, `NavigationService`), 스냅샷, 저장, 클라이언트 표시가 모두 평면이다. docs/09와 docs/15 F35-009가 여러 층을 F-11로 미뤄 두었다.
- **결정**: 다층 출입은 이번에 만들지 않는다(안전하게 끝낼 수 없는 크기, 프로토콜·저장 형식이 바뀜). 대신 **1층만 들어감 + 계단 자리에 가구 더미 + 일부 건물은 입구부터 막힘**. 사용자 요청의 "2,3,4층 구현"은 줄인 것이므로 보고에 그대로 적는다. 규칙이 뽑은 "열린 층수(2~4)"는 `open_levels`로 남겨 두어 F-11이 생기면 그대로 쓴다.
- **규칙** (`BusanBuildingAccess.decide(rect, levels, settings)`): 실제 건물 가운데 `tall_building_levels_from`(5)층 이상이 높은 건물. 그중 `entrance_blocked_per_10000`(2500 = 25%)은 입구부터 막힘, 나머지는 `tall_open_levels_min..max`(2~4)층까지 열리고 그 위는 계단이 막힘. 뽑는 값은 `sha256("busan|access|x|z|w|d")`(팩의 건물 사각형)에서 8자리씩. 월드 시드·다른 건물·구역 수와 무관하므로 서버와 클라이언트가 같고, 구역을 덧붙여도 바뀌지 않는다.
- **입구부터 막힌 건물**: 바깥문 자리 전부에 `dev_blocked_door`("막힌 문", 문이 아닌 막는 변 조각), 방·컨테이너 없음, `NpcHomePicker.is_home`이 거절, 건물 요약에 `sealed` 키.
- **계단이 막힌 건물**: 바깥벽 옆 타일 하나(모서리 먼저)가 계단 자리. 그 타일과 방 사이 변에 `dev_furniture_pile`("가구 더미") 1~3조각. 컨테이너·NPC 자리(집·침대·물)·문 옆 타일은 고르지 않고, 나머지 모든 타일이 여전히 바깥문에서 걸어서 닿아야 한다(아니면 다음 후보, `stair_tile_tries` 16). 건물 요약에 `blocking` 키.
- **화면이 묻는 API** (`BusanMapGenerator`): `levels_of(building) -> int`(보이는 층수), `access_of(building) -> BusanBuildingAccess`(`shown_levels, tall, entrance_blocked, open_levels, built_levels, stairs_blocked, stair_tile, pile_pieces`, `has_stair_pile()`, `enterable_levels()`), `is_entrance_blocked(building) -> bool`, `enterable_levels_of(building) -> int`(지금은 0 또는 1).
- **배포 팩 결과**: p0 높은 건물 52채 = 입구 막힘 11 + 계단 막힘 41(열린 층수 2층 18, 3층 15, 4층 8), 계단 자리를 못 찾은 건물 0, NPC가 살 수 있는 건물 505. south 5채 = 2 + 3, 살 수 있는 건물 260.
- **알아 둘 것**: 새 조각 둘은 구조물 카탈로그에 있으므로 플레이어의 짓기 요청도 받아 준다(비용 나무 4·못 2, 따로 막지 않았다). 지도가 놓은 조각은 주인이 플레이어가 아니라서 철거 요청이 거절된다(`not_owner`), 치우는 방법은 없다. 그림은 아직 없다(화면 작업자 몫).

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

### 2026-12-03 화면 (4단계, 에이전트 결정. 수치는 모두 PROVISIONAL, 미술 승인 아님)
- 부산 월드일 때만 켜진다. 절차 맵에서는 `BusanTerrainVisuals.handles()`가 거짓이고 `GroundHeight.is_flat()`가 참이라 기존 경로 그대로다(높이 조회는 0).
- `GroundHeight`(`scripts/presentation/ground_height.gd`): 표시 전용 정적 조회. `ClientTerrain`에 묶이고 `BusanCellTerrain` 128칸을 따로 캐시한다. 서버 규칙·전송 좌표는 y=0 그대로(H1). 클라이언트는 그릴 때만 `lifted()`로 올리고, 건축 조준 광선은 `flattened()`로 평면에 되돌린다.
- 셀마다 그리는 것: 땅 메시 1개(51×51 꼭짓점 2601개, 삼각형 5000개, 표면 색은 100×100 RGB 텍스처 1장), 계단·옹벽·간판 판을 합친 상자 MultiMesh 1개(있을 때만), 고층 껍데기 MultiMesh 1개(있을 때만), 나무 MultiMesh(있을 때만), 물·다리 평면(있을 때만). 실제 창에서 본 셀당 그리기 항목은 2~3개. 그림자·투명 없음.
- 배경(여백) 셀은 꼭짓점을 5타일마다(11×11), 텍스처는 타일당 1픽셀.
- 고층 껍데기: 1층 지붕 처마 높이부터 `levels`만큼(층고 2.8m, 최대 40층) 상자. 창은 셰이더 줄무늬. 플레이어가 들어간 건물의 껍데기는 통째로 숨기고, 카메라와 플레이어 사이를 가리는 껍데기는 셰이더에서 원뿔 모양으로 잘라낸다(기존 지붕 숨김과 같은 초점).
- 간판: 판은 상자 MultiMesh에 넣고 글자는 `Label3D` 14개 풀을 가까운 간판(34m 안)에만 돌려 쓴다.
- 알려진 한계: (1) 구조물(1층 벽)은 관심 반경(2셀)까지만 오는데 껍데기는 3셀까지 그려서, 먼 건물은 1층 없이 껍데기만 보인다. (2) 마당 장식은 원점 높이만 따라간다. (3) 월드 지도 오버레이와 NPC 디버그 표시는 높이를 따르지 않는다. (4) 바다 수면과 해수면 높이의 평평한 땅이 겹칠 수 있다. (5) 셀 경계 법선은 한쪽 셀만으로 계산한다. (6) 옹벽 상자는 화면에서 또렷이 확인하지 못했다. 계단 타일은 시험 위치 주변에 없어서 화면 확인을 못 했다.
- 막힌 입구·계단 더미는 건드리지 않았다(총괄이 병합 뒤 연결).
- 실제 창 확인(RTX 2060, 1280×720, 시작 지점 cell_9_13): 프레임 전체 드로우콜 554~819(절차 맵 같은 조건 446~448), 로딩 뒤 120fps 안팎. PC 메모리가 거의 찬 상태라 로딩 시간(15~54초)과 프레임 시간은 믿을 수 없는 값이다.

## 6. 인계 (2026-12-03)

§5(2026-11-30)의 뒤를 잇는다. §5의 문장은 그대로 두었다. 마무리 측정과 캡처는 2026-12-04에 했다.

### 작업 위치가 D: 로 옮겨졌다
- 앞 작업자는 C: 가 가득 차서 멈췄다. 지금 작업 폴더는 `D:/LAST-HAVEN/Project-ZSS-wt-busan`(브랜치 `busan-phase0`, git 공통 폴더 `D:/LAST-HAVEN/Project-ZSS/.git`)이다. C: 의 사본(`C:/Users/.../Desktop/클로드/Project-ZSS*`)은 얼린 백업이고 쓰지도 지우지도 않았다.
- 자료는 `D:/LAST-HAVEN/Project-ZSS-downloads/busan`, Godot은 `D:/LAST-HAVEN/godot/Godot_v4.7.2-stable_win64_console.exe`.
- 실행할 때 `TEMP`·`TMP`·`TMPDIR`·`APPDATA`·`LOCALAPPDATA`를 `D:/LAST-HAVEN/{tmp,appdata,localappdata}`로 돌렸다. 그래서 `user://`는 `D:/LAST-HAVEN/appdata/Godot/app_userdata/LAST HAVEN`이다(시험 저장 `busan_try_saves/fin2_*`가 거기 남아 있다. 지우지 않았다).
- D: 는 느리다. 가져오기(import)와 테스트 묶음이 C: 때보다 오래 걸린다(묶음 680개에 20분). 시간 측정값에는 디스크 영향이 들어 있다.
- 임시 도구는 `D:/LAST-HAVEN/scratch/fin2`(캡처 실행 `run.sh`, 길 따라 가는 대본 만들기 `route.mjs`, CRLF를 지키는 치환 `rep.mjs`), 앞 작업자 것은 `D:/LAST-HAVEN/scratch/fin`, `shots_busan`.

### 끝난 것 (커밋됨)
- 실패하던 테스트 2건의 원인과 수정(b53d361): (1) `busan_map_service_test`의 좀비 수: BSN-20 안전 반경(40m)이 시작 셀 하나를 통째로 비워 20이 아니라 16마리. 테스트가 "길이 반경 밖에 있는 셀"만 세도록 고쳤다. (2) `busan_map_measure_test`의 NPC 집: 명단을 심은 뒤 셀이 내려가 NPC가 메모리에 없었다. 집 셀을 먼저 올리고 세도록 고쳤고, 좀비 경로를 거리 띠별로 재게 했다.
- 화면 고침(acbf655): 위층 껍데기 색을 1층 외장에 맞춤(BSN-23), 지붕을 껍데기 꼭대기로(BSN-24), 셰이더와 상자 재질의 색 공간(sRGB) 맞춤. `capture_walk.gd`에 `settle`·`cutout`·`buildings`.
- 캡처 15장(e103752): `art/samples/busan/`(가져오기 제외 `.gdignore`). 목록과 그림마다 보이는 문제는 docs/11 §18.
- 벤치(ee8d483): `tools/perf_bench.sh --map=procedural|busan_namgu`, 클라이언트 드로콜·프레임 중앙값, docs/18에 두 줄.
- 문서: docs/03 §10, docs/09 §15.3.5, docs/11 §18, docs/15 §35.2, 이 절.
- 돌린 테스트: 묶음 680개 통과(파일 78개, 1209초), 화면 묶음 63개 통과, 벤치 묶음 7개 통과. `tools/check.sh` 전체 검사는 돌리지 않았다(지시).

### 안 한 것
- 2~4층 출입(BSN-19). 엔진에 층이 없다(F-11). 필요한 일은 docs/15 §35.1 끝.
- 남쪽 구역(`namgu_yongho_south`)의 화면 확인과 해안 캡처.
- 타이틀 화면의 출처 문구, export 빌드 확인, 치울 수 있는 가구 더미, 실내 천장, 가게 진열창.
- main 병합, push, PR(지시대로 하지 않음).

### 확인 못 한 것
- 부산 실시간 서버 틱 p95 112.9ms가 어느 단계에서 나오는지(docs/15 §35.2).
- 간판 글자 한 글자가 판 없이 벽에 떠 보인 곳의 원인(`d_retaining_wall.png` 왼쪽).
- 벽돌·패널 껍데기 색은 마지막 캡처 한 번으로만 봤다.
- 절차 생성 맵 화면이 그대로인지는 같은 자리 캡처를 앞 작업자의 캡처(`shots_busan/p_after1.png`)와 눈으로만 비교했다(픽셀 비교 안 함).
- 좀비가 계단·옹벽 둘레에서 실제로 걷는 모습(경로 수치만 있음), 접속자 여럿, 다른 PC.

### 임시값
- BSN-20(안전 반경 40m), BSN-21(막힌 문·가구 더미 그림), BSN-22(3셀부터 먼 건물 상자), BSN-23(껍데기 색), BSN-24(지붕 올리기). 전부 docs/15 §35.2. 화면 수치는 `data/tuning/busan_presentation_settings.tres`.

### 실행 명령
```
G="D:/LAST-HAVEN/godot/Godot_v4.7.2-stable_win64_console.exe"
# 서버(부산)와 클라이언트
"$G" --headless --path . -- --server --port=24700 --map=busan_namgu --save-root=user://busan_try_saves/<이름>
"$G" --path . -- --client --connect=127.0.0.1:24700 --player-key=<키> --character-name=<이름>
# 남쪽 구역까지
"$G" --headless --path . -- --server --map=busan_namgu --map-regions=namgu_yongho_south --save-root=user://busan_try_saves/<이름>
# 테스트
GODOT="$G" bash tools/run_tests.sh --filter=busan_
# 벤치(두 맵, 같은 조건)
ZSS_PERF_WARMUP_SECONDS=60 ZSS_PERF_READY_SECONDS=120 ZSS_PERF_CONNECT_SECONDS=60 GODOT="$G" bash tools/perf_bench.sh --map=procedural
ZSS_PERF_WARMUP_SECONDS=60 ZSS_PERF_READY_SECONDS=120 ZSS_PERF_CONNECT_SECONDS=60 GODOT="$G" bash tools/perf_bench.sh --map=busan_namgu
# 캡처(대본은 tools/capture_walk.gd 머리말)
ZSS_CAPTURE_PATH=<폴더>/x.png ZSS_CAPTURE_SCRIPT="ready;settle;sleep:4;settle;info;capture:a.png;quit" "$G" --path . --resolution 1280x720 --script res://tools/capture_walk.gd -- --client --connect=127.0.0.1:24700 --player-key=<키>
```
부산 맵은 옵션이다. 옵션 없이 시작한 서버는 절차 생성 맵이다(`busan_map_settings.tres`의 `enabled = false`).

### 2026-12-04 전체 검사 (총괄, D: 디스크)

- `tools/check.sh` 두 번: 두 번 모두 테스트 1785개 통과·실패 0, "resources still in use" 없음. 두 번 모두 스모크의 멀티플레이 단계가 실패해 종료 코드 1(클라이언트 둘이 접속 못 함).
- 원인(확인함): 스모크는 서버를 띄우고 2초 뒤 클라이언트를 3초 돌린다. D: 에서는 서버 출력을 파일로 받으면 시작이 약 50초 걸린다(같은 실행을 출력 버리고 돌리면 전체 5.8초, 파일로 받으면 57.6초). 줄마다 디스크에 쓰는 비용이다. 코드 문제로 보이지 않지만 main 을 같은 디스크에서 돌려 비교하지는 못했다.
- 같은 장면을 출력을 파이프로 받고 클라이언트를 22초 뒤에 띄워 손으로 돌리면 둘 다 "joined world", "character created without a creation screen", 서버·클라이언트 모두 exit_code=0 (프로토콜 26).
- 그래서 병합 조건(check.sh 종료 코드 0)은 아직 채우지 못했다. 빠른 디스크에서 `tools/check.sh` 를 다시 돌려야 한다.

### 2026-12-04 알려진 문제 고치기 (에이전트 결정. 수치는 모두 PROVISIONAL)

사용자 원문(이 문제들을 먼저 고칠지 묻는 말에): "2번하고 1번". 순서는 서버 틱 → 접속 부하 → 화면 → 건축 목록. 임시값은 docs/15 §35.3(BSN-25~).

**1. 서버 틱**

- 전에 적은 p95 112.9ms는 대부분 측정 때 함께 돌던 다른 Godot 3개 탓이었다(다른 Godot 없이 고치기 전 코드로 7.7 / 16.1 / 107ms).
- 부산에만 있던 것: 셀이 올라오는 틱의 셀 계획·지형 계산(조각 목록을 매번 다시 만듦), 접속자 둘레 아홉 셀을 한 틱에 지음(758ms), 조각 하나 놓기 약 100µs.
- 고친 것: 조각 목록을 한 번만 만들기, 놓지 않는 바닥은 만들지 않기, 놓기 검사 줄이기, 가까운 셀은 올라오는 틱에 하나씩 짓기(BSN-25).
- 결과(같은 조건의 전후는 헤드리스 측정뿐): 셀 계획 중앙값 8.73 → 4.1ms, 가장 빽빽한 셀 96.6 → 66~69ms, 조각 하나 99 → 73µs. 고친 뒤 실시간 벤치 부산 4.80 / 9.18 / 133ms, 절차 생성 3.55 / 5.81 / 42.2ms(다른 Godot 없음).
- 못 채운 것: 빽빽한 셀 60ms·셀 계획 4ms 목표, 부산 최대 133ms의 원인, 두 맵 공통인 좀비 단계의 60~100ms.
- 측정에 쓴 임시 코드(틱·함수별 시간)는 지웠다. `tools/capture_walk.gd`의 `settle`은 이제 1초마다 구조물 수를 찍는다.

**2. 접속 부하**

- 접속 조각이 메모리의 구조물 전부(27,490개)의 행을 만들고 나서 버리고 있었다: 접속 한 번에 220ms. 접속자의 셀만 보게 고쳤다.
- 한 번에 여러 셀을 얻을 때 가까운 셀부터 보낸다(BSN-26, 두 맵 모두).
- 도착 시간(다른 Godot 없음): 새 서버 첫 접속 약 4초, 다 지어진 서버 약 2초. 고치기 전후가 같다. 줄어든 것은 접속 틱(벤치 최대 133 → 54ms).
- "25~40초"는 `settle`이 끝난 시각(시작 6.5초 + 조용한 5초 포함)을 부하가 있을 때 잰 값이었다. 같은 조건의 예전 값은 없다.
- 남은 것: 새 서버의 4초는 `max_pieces_per_tick` 24가 정한다(올리면 틱이 길어짐, 두 맵 공통 값). 프로토콜 번호는 바꾸지 않았다.

**4. 건축 목록**

- 막힌 문·가구 더미는 클라이언트 단축키(1~4)에는 원래 없었다. 서버 카탈로그에는 있어서 놓기 요청을 직접 보내면 지을 수 있었다.
- 고친 것: `StructureDefinition.player_buildable`(두 구조물만 false). 서버 `try_place`가 `not_player_buildable`로 거절하고, `StructureCatalog.player_buildable_ids`가 지을 수 있는 목록이다(BSN-34). 맵이 놓는 길은 그대로.
- 치우는 방법은 만들지 않았다. 사용자가 정할 것으로 docs/15 §35.3에 열어 두었다.

**3. 화면** (BSN-27 ~ BSN-33, docs/15 §35.3. 그림은 docs/11 §18 덧붙임)

- 위층 창: 1층 창 크기로 줄이고 틀·살·커튼·밝기 차이를 셰이더로 그림. 전에는 약 1.63 × 1.29m의 검은 칸이었다.
- 가게 진열창: 문 양옆 얇은 상자(벽은 그대로). 셀의 상자 묶음에 넣어 그리기 호출은 늘지 않는다.
- 1층 벽의 떠 있는 글자: 간판이 아니라 집 안 보관함 이름표("… (수색 전)")의 끝이 벽을 뚫고 나온 것. 부산 맵에서만 벽 뒤 보관함의 이름표를 만들지 않는다.
- 잘라 보기: 카메라 → 플레이어 선분이 지나는 껍데기만 자른다. 전에는 화면의 원 안에 걸리는 껍데기를 모두 잘랐다.
- 어둡고 남색: 해질녘 아님(시간 조명 없음). 부산 도로 색이 파란 회색이었다. 부산 땅 색만 바꿨다. 그늘의 푸른 빛과 먼 안개는 공통 조명이라 그대로.
- 땅 경계: 텍스처 알파에 땅 종류를 넣고 셰이더가 경계를 또렷하게 그린다. 계단·옹벽 상자는 그대로(고치지 않음).
- 7×7셀 밖: 실측 높이를 따르는 거친 땅 한 장(600m까지).
- `tools/capture_walk.gd`: 자유 카메라(`eye`·`eyerel`) 뒤에는 `wait:10`을 넣어야 그 화면이 찍힌다(같은 프레임에 찍으면 앞 화면이 나온다). `farground:0|1` 단계 추가.
- 전 캡처의 카메라 값은 남아 있지 않았다. 이번 대본(서버 `--map=busan_namgu`, 클라이언트 1280×720):

```
ready;settle:60;info;wait:10;capture:a_game_spawn.png;
hud:0;eyerel:0,420,1,0,0,0;wait:10;capture:g_top.png;eyerel:-150,110,190,0,0,0;wait:10;capture:g_oblique.png;uneye;hud:1;
goto:476.5,767.5;goto:499.5,768.5;goto:545.5,768.5;goto:545.5,692.5;settle:30;info;
hud:0;eye:547.5,22.5,683.5,536.2,21.2,682.5;wait:10;capture:f_shop_sign.png;eye:549,25,714,538,20,684;wait:10;capture:f_shop_street.png;uneye;hud:1;
goto:545.5,768.5;goto:471.5,767.5;goto:412.5,767.5;goto:412.5,722.5;settle:30;info;
hud:0;face:411,720.5;wait:10;capture:e_apartment_blocked_door.png;
eye:440,52,770,405,27,712;wait:10;capture:e_apartment_block.png;eye:427,31,711,415,25,717;wait:10;capture:e_apartment_furniture_pile.png;uneye;hud:1;
goto:412.5,767.5;goto:353.5,767.5;goto:353.5,794.5;settle:30;info;
hud:0;wait:10;capture:b_hill.png;eyerel:25,45,35,0,0,0;wait:10;capture:b_hill_from_above.png;eyerel:0,6,28,0,2,-10;wait:10;capture:d_retaining_wall.png;uneye;hud:1;
goto:347.5,798.5;goto:289.5,832.5;goto:286.5,832.5;goto:286.5,833.5;goto:281.5,835.5;goto:280.5,835.5;goto:280.5,845.5;goto:281.5,851.5;goto:281.5,852.5;goto:285.5,861.5;goto:285.5,862.5;goto:289.5,871.5;goto:289.5,872.5;goto:292.5,877.5;settle:20;info;
wait:10;capture:c_steps_game.png;hud:0;eyerel:7,5,-9,0,1,2;wait:10;capture:c_steps.png;quit
```

절차 생성 맵(서버 `--map=procedural`): `ready;settle:20;info;wait:10;capture:h_procedural_game.png;hud:0;eyerel:25,45,35,0,0,0;wait:10;capture:h_procedural_from_above.png;quit`

- 그리기 호출: 같은 자리·같은 화면에서 먼 땅을 켜고 끄면 760 / 759(먼 땅 = 1, 삼각형 1,122개). 진열창·창·땅 셰이더는 기존 묶음·재질을 쓰므로 0. 시작 지점 게임 화면은 고치기 전 771~846, 뒤 822~827(좀비·시점에 따라 흔들림). 다른 자리의 전 수치는 카메라 방향이 달라 견줄 수 없다.
- 절차 생성 맵의 게임 화면은 전 캡처와 눈으로 같았다(그리기 호출 447 → 456, 보이는 좀비 차이).
- 가구 더미 캡처는 따로 걸어가서 찍었다(`goto:476.5,767.5;goto:412.5,767.5;goto:412.5,722.5` 뒤 위의 eye). 왼쪽 건물의 둥근 구멍은 자유 카메라와 플레이어 사이를 가리는 껍데기가 잘린 것이다.
