# 사실감 2단계 시험판: 건물·땅·나무

2026-11-30 · `art-real-env` · 기준 `art-real-pilot` `9017f4f` (main `663ea57` 위) · 메인에 넣지 않는 비교용

## 사용자가 정한 것

> "좀 더 캐릭터를 리얼리티하게 어렵나" → "2단계 진행하자"

시험판 사람·좀비(`art-real-pilot`)가 저폴리 집과 어울리지 않았다. 조정자가 "시험판은 다음에 어떻게 할까요? (브랜치에 보관 / 건물까지 2단계로)"라고 물었고 답은:

> "건물까지 2단계"

외부 소재에 대해서는:

> "로그인이 필요해도 무료로 저작권 문제 없이 상업적으로 쓸 수 있으면 나한테 추천해도 돼"

에이전트는 로그인하지 않았다. 받은 소재는 ambientCG와 Poly Haven(둘 다 CC0, 로그인 없음)뿐이다.

## 작업 중에 정한 것 (2026-11-30, 에이전트가 정함 · 사용자 확인 전)

- 조각 이름·피벗·크기는 그림체 A와 같게 한다. 게임 코드는 조각을 고르는 한 곳(`StyleAModels.mesh_for`)과 땅 재질만 바뀐다.
- 텍스처는 GLB에 넣지 않는다. GLB의 재질 이름 `rp_<키>`를 보고 게임이 키마다 하나뿐인 공유 재질로 바꾼다(`scripts/presentation/realpilot_env.gd`). 같은 키를 쓰는 조각은 텍스처 한 장을 같이 쓴다.
- 게임은 벽·지붕·바닥 조각을 늘려서 쓴다(1m 벽을 벽 길이만큼, 단위 지붕을 집 크기만큼). 사진 텍스처가 같이 늘어나면 안 되므로 셰이더(`assets/shaders/realpilot_env.gdshaderinc`)가 "늘린 뒤의 미터 좌표"로 텍스처를 입힌다. 조각의 UV는 문짝·나무껍질·잎·철망에만 쓴다.
- 조각 하나에 표면은 1~3개까지. 낡은 느낌(바닥 쪽 어두움, 이끼, 녹, 창 밑 얼룩)은 텍스처가 아니라 정점 색으로 넣었다.
- 노멀맵은 받아 두었지만 **끈 채로 둔다**. 켜면 GPU 중앙값이 0.05~0.10ms 늘고 텍스처 메모리가 6.7MB 늘어나는데, 게임 거리의 화면에서는 차이가 거의 보이지 않았다(아래 수치). `RealPilotEnv.use_normal_maps`로 켤 수 있다. 거칠기 맵은 쓰지 않고 재질마다 상수 하나다.
- 사진 텍스처는 게임의 흐린 조명에서 그림체 A보다 훨씬 어둡게 나왔다. 재질마다 밝기·색 배율(`KEY_TINT`, 1.0~1.6)을 넣어 맞췄다.
- 도로 안쪽 가장자리 한 칸을 보도로 그린다(시험판일 때만, 길 폭이 3칸 이상일 때만). 보기만 바뀌고 이동·충돌은 그대로다.
- 마을 땅은 흙 대신 풀 텍스처에 색만 조금 죽여 썼다. 흙 텍스처로 하면 마을 전체가 황토색 사막처럼 보였다.

## 받은 것

원본은 저장소 밖 `C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads/ambientcg/`, `…/polyhaven/`에만 있다. 파일별 주소·해시·라이선스 표는 `assets/models/realpilot/env/LICENSES.md`.

| 키 | 소재 | 출처 |
| --- | --- | --- |
| siding | WoodSiding009 (+ Leaking003 얼룩) | ambientCG |
| brick | Bricks097 | ambientCG |
| panel | painted_plaster_wall (+ Leaking003) | Poly Haven |
| logs | Wood076 | ambientCG |
| metal_siding | CorrugatedSteel003 (+ Leaking003) | ambientCG |
| corrugated | worn_corrugated_iron | Poly Haven |
| plaster | PaintedPlaster017 | ambientCG |
| trim | PaintedWood009C | ambientCG |
| door | Door001 (유리 칸을 나무 판으로 바꿈) | ambientCG |
| roof_tile | RoofingTiles014B | ambientCG |
| roof_slate | grey_roof_tiles_02 | Poly Haven |
| roof_tar | bitumen | Poly Haven |
| floor_wood | WoodFloor067B | ambientCG |
| floor_tile | Tiles141 | ambientCG |
| concrete | Concrete040 | ambientCG |
| grass | Grass004 + Ground037 | ambientCG |
| forest_floor | Ground023 | ambientCG |
| dirt | Ground054 | ambientCG |
| asphalt | Asphalt027C | ambientCG |
| sidewalk | PavingStones136 | ambientCG |
| gravel | Gravel022 | ambientCG |
| bark | Bark012 | ambientCG |
| rock | Rock057 | ambientCG |
| planks | Planks012 | ambientCG |
| rust_metal | PaintedMetal013 | ambientCG |
| leaves | LeafSet024 (잎 9장을 흩뿌려 이어 붙는 잎 면으로 만듦) | ambientCG |
| needles | LeafSet019 (같은 방식) | ambientCG |
| chain_link | Fence003 | ambientCG |

모두 CC0다. 라이선스는 두 사이트의 라이선스 페이지(사이트 전체 CC0)로 확인했고, 소재별 라이선스 항목은 두 API에 없어서 따로 확인하지 못했다. 저장소에 들어간 텍스처는 50개 5.9MB(색 28장: 1024² 8장, 512² 20장 / 노멀 22장 512²)다. `tools/blender/realpilot_env_textures.py`가 내려받은 폴더에서 다시 만든다.

## 만든 것 (53조각, GLB 합계 1.9MB)

생성기는 `tools/blender/realpilot_env_{walls,roofs,nature,yards}.py`, 공통 도구는 `realpilot_env_common.py`다. 모두 `blender -b --factory-startup --python-exit-code 1 --python <파일>`로 돌리고, 내보낼 때 삼각형 예산과 "그림체 A 조각과 같은 경계 상자"를 검사한다.

| 묶음 | 조각 (삼각형) |
| --- | --- |
| 외벽 | house_siding 96 / 창 340, apartment_panel 64 / 226, cabin_logs 300 / 844, trailer_metal 228 / 650, villa_brick 64 / 248, workshop_metal 56 / 258 |
| 구조 벽 | dev_wall 112, window_wall 384, dev_door 254, door_leaf 404, dev_floor 36 |
| 바닥 | floor_wood, floor_tile, floor_concrete 각 28 |
| 지붕 | roof_gable 680, roof_gable_slate 680, roof_flat 410, roof_apartment 422, roof_villa 270, roof_trailer 972, villa_parapet 44 |
| 자연 | tree_broadleaf 2,549, tree_conifer 2,282, bush 996, rock 162 |
| 마당 | wood_fence 362, block_wall 256, chain_fence 266, lawn 128, gravel_drive 224, concrete_drive 328, mailbox 264, shrub 892, small_tree 1,346, flowerbed 380, trash_bin 374, bike_rack 764, clothesline 620, plastic_chair 736, gas_cylinder 586, cargo_container 1,032, pallet_stack 720 |
| 그 밖 | trailer_step 352, trailer_running_gear 840, repair_roller_door 572, bricks 420, bridge_rail 220 |

땅(풀·숲 바닥·밭·마을·아스팔트·보도·자갈·다리 판자)은 조각이 아니라 재질이다. 실내 가구, 물, 보관함은 이번 범위가 아니라서 그림체 A 그대로 나온다.

집 한 채 묶음(외벽, 창, 구조 벽, 문틀, 문짝, 박공지붕, 나무 바닥, 나무 울타리 8조각): 2,276삼각형, 공유 재질 9개(trim, siding, glass, plaster, door, rust_metal, roof_tile, floor_wood, planks). 그림체 A는 조각마다 재질 1개다.

## 게임 연결

- `ClientPresentationSettings.environment_model_set` (`"style_a"` 기본, `"realpilot"`). 기본값에서는 지금까지와 똑같다.
- `"realpilot"`이면 `StyleAModels.mesh_for()`가 `assets/models/realpilot/env/<같은 이름>.glb`를 먼저 찾고, 없거나 규칙에 안 맞으면 그림체 A 조각을 쓴다. `TerrainVisuals`·`WorldMapVisuals`는 땅 색 대신 사진 재질을 쓴다.
- `scripts/domain`, `scripts/services`는 건드리지 않았다.
- 켜는 법: `data/tuning/client_presentation_settings.tres`에 `environment_model_set = "realpilot"` (캐릭터까지는 `actor_model_set = "realpilot"`도). 커밋에는 넣지 않았다.

## GPU 시간

Windows, RTX 2060, Godot 4.7.2 Vulkan Forward+, 1600×900 창, VSync 끔. 생성된 마을(씨앗 777)의 집 앞 거리, 반경 3셀(49셀)의 건물·마당·땅·나무가 그려진 상태에서 걷는 좀비 근거리 20 + 원거리 200. 120프레임 뒤 240프레임을 `RenderingServer.viewport_get_measured_render_time_gpu()`로 쟀다(`tools/realenv_view.gd`, `ZSS_REALENV_MODE=perf`). 각 두 번, 표는 두 번의 값.

| 건물·땅 | 캐릭터 | 노멀맵 | GPU 중앙값 ms | 95백분위 ms | 프레임 삼각형(그림자 포함) | 드로 콜 | 텍스처 메모리 MB |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1단계 | 1단계 | – | 1.127 / 1.124 | 1.488 / 1.486 | 1,008,659 | 767 | 115.8 |
| 시험판 | 1단계 | 끔 | 1.488 / 1.480 | 1.866 / 1.854 | 1,178,925 | 885 | 124.9 |
| 시험판 | 1단계 | 켬 | 1.566 / 1.579 | 1.937 / 1.948 | 1,178,925 | 885 | 131.6 |
| 1단계 | 시험판 | – | 1.549 / 1.546 | 1.974 / 2.079 | 1,601,202 | 1,367 | 126.5 |
| 시험판 | 시험판 | 끔 | 1.817 / 1.784 | 2.287 / 2.480 | 1,771,468 | 1,485 | 135.6 |
| 시험판 | 시험판 | 켬 | 1.840 / 1.833 | 2.466 / 2.227 | 1,771,468 | 1,485 | 142.3 |

건물·땅만 시험판으로 바꾸면 중앙값이 약 0.36ms(1.32배) 늘고, 삼각형 1.17배, 드로 콜 1.15배, 텍스처 메모리 +9MB다. 캐릭터까지 시험판이면 1단계 대비 약 0.68ms(1.6배)다. 다른 GPU, 낮은 사양, 실제 서버 접속 상태의 256마리는 재지 않았다.

## 화면

`tools/realenv_view.gd`가 게임의 실제 코드(`ProceduralMapGenerator`, `TerrainVisuals`, `BuildingDecorVisuals`, `WorldMapVisuals`)로 생성 마을을 그리고 게임의 흐린 낮 설정으로 1600×900을 찍는다. 벽 구조물은 서버가 놓는 것과 같은 조각 목록으로 그렸다. 같은 카메라로 두 장씩이다.

| 파일 | 내용 |
| --- | --- |
| [street_style_a.png](../art/samples/realpilot/env/street_style_a.png) / [street_realpilot.png](../art/samples/realpilot/env/street_realpilot.png) | 거리. 1단계 건물 + 1단계 캐릭터 / 시험판 건물 + 시험판 캐릭터 |
| [house_style_a.png](../art/samples/realpilot/env/house_style_a.png) / [house_realpilot.png](../art/samples/realpilot/env/house_realpilot.png) | 집 한 채 가까이 |
| [top_style_a.png](../art/samples/realpilot/env/top_style_a.png) / [top_realpilot.png](../art/samples/realpilot/env/top_realpilot.png) | 게임 카메라의 가장 먼 거리(10m)·가장 가파른 각도(-1.2rad)로 위에서 |
| [street_villa_realpilot.png](../art/samples/realpilot/env/street_villa_realpilot.png), [street_trailer_realpilot.png](../art/samples/realpilot/env/street_trailer_realpilot.png), [street_apartment_style_a.png](../art/samples/realpilot/env/street_apartment_style_a.png) / [street_apartment_realpilot.png](../art/samples/realpilot/env/street_apartment_realpilot.png) | 빌라·트레일러 구역(시험판만), 아파트 패널 건물(앞쪽은 빌라 벽돌 모서리, 두 장) |
| [game_realpilot.png](../art/samples/realpilot/env/game_realpilot.png) | 실제 게임 창(로컬 서버 접속, `tools/capture_view.gd`), 두 설정 모두 `realpilot` |

도구의 해 방향을 고쳤다. `art-real-pilot`의 `tools/realpilot_view.gd`가 장면 파일의 해 변환을 행과 열을 바꿔 읽어서 해가 아래에서 위로 비추고 있었다(그 브랜치의 거리 그림이 실제 게임보다 어둡고 지붕이 그늘져 보인 이유). 이 브랜치에서 두 도구 모두 고쳤다. 앞 브랜치의 그림은 다시 찍지 않았다.

### 직접 열어 본 평가

좋은 점

- 사람·좀비와 집이 이제 같은 게임처럼 보인다. 1단계 그림에서는 사진 질감 캐릭터만 떠 있었는데, 시험판 거리에서는 벽 판자, 기와, 울타리, 아스팔트가 같은 결이다.
- 벽이 스티커가 아니다. 창틀·창턱·처마 물받이·박공 환기창·문짝 판이 실제로 튀어나와 있어 가까이에서도 버틴다. 반쯤 내려온 블라인드와 창 밑 얼룩이 버려진 집 느낌을 준다.
- 벽을 길게 늘여도 판자·벽돌 크기가 일정하다(늘린 뒤의 미터로 입히기 때문).
- 땅이 가장 많이 달라졌다. 아스팔트 균열, 보도 블록, 자갈 진입로, 풀이 위에서 보는 게임 시점에서 잘 읽힌다.
- 나무가 덩어리가 아니라 잎 사이로 하늘이 보이는 나무다.

나쁜 점

- 전체가 2000년대 중반 게임처럼 보인다. 텍스처는 사진인데 조명이 단순해서(노멀맵 끔, 반사·간접광 없음) "사실적"이라기보다 "오래된 3D 게임"에 가깝다. 그림체 A의 깔끔한 통일감은 없어졌다.
- 유리가 짙은 남색 단색이라 창이 구멍처럼 보인다. 반사나 실내가 비쳐 보이는 처리가 없다.
- 사진 텍스처가 반복된다. 넓은 풀밭과 도로에서 4m마다 같은 무늬가 보이고(큰 무늬를 한 번 더 섞어 줄였지만 남는다), 긴 지붕의 기와도 격자로 반복된다.
- 트레일러 외벽은 금속이 아니라 낡은 나무 판자처럼 보인다(`metal_siding` 텍스처가 흐릿하다). 지붕 솔기는 위에서 보면 점선처럼 깨진다.
- 울타리 나뭇결이 세로 판자를 가로질러 흐른다(가로 판자 텍스처를 그대로 썼다).
- 집 모서리에 15cm쯤 파인 틈이 있어 안쪽 벽이 세로 띠로 보인다. 그림체 A에도 있던 틈인데 사진 질감에서는 더 눈에 띈다. 문 칸 위쪽은 외벽이 없어 안쪽 벽 재질이 처마까지 올라간다.
- 지붕 세부(용마루, 물받이, 박공 벽 위치)가 집 크기에 비례해 늘어난다. 8m 집에서는 맞지만 20m 집에서는 용마루가 60cm 폭이 되고 박공 벽이 40cm 들어간다.
- 실내 가구·보관함·물·바닥에 떨어진 아이템은 그림체 A 단색 그대로라서, 집 안에 들어가면 다시 두 그림체가 섞인다.
- 실제 게임 창(`game_realpilot.png`)은 도구 그림보다 어둡다. 시작 지점의 손으로 만든 건물 둘(외벽 조각 없이 구조 벽만)과 도로만 찍혔고, 생성 마을까지 걸어가서 찍지는 못했다.
- 풀밭 조각이 여러 장 이어 붙을 때 조각마다 텍스처가 따로 시작해 이음매가 보일 수 있다.

## 검사

- 새 테스트 `tests/unit/realpilot_env_test.gd` 5개: 기본값이 `style_a`이고 모르는 이름을 거절, 시험판 조각 53개가 그림체 A와 같은 이름·경계 상자(3.5cm 또는 3.5%)·표면 1~3개·공유 재질·조각당 3,500삼각형 이하, 없는 조각은 그림체 A로 내려감, 집 한 채 묶음 4,000삼각형·재질 9개 이하와 텍스처 1024 이하·60장 이하, 보도 띠 위치.
- 전체 검사 `tools/check.sh`를 검사 잠금을 잡고 두 번 돌렸다. 두 번 모두 종료 코드 0, 테스트 1,628개 통과·실패 0, 스모크 통과("all checks passed"). 자동 검사 통과는 그림 승인이 아니다.
- 아파트 유형은 생성 마을에서 1층짜리 상자 건물로 나온다(게임의 건물 규칙이 그렇다). 아파트 패널 재질은 이 그림으로만 확인했다.

## 확인하지 못한 것

- 사용자 눈으로 본 승인(그림은 사용자가 정한다).
- 통나무집·정비소: 생성 마을에 없어서 조각 단독으로만 봤다. 화물 컨테이너·팔레트·벽돌 더미·셔터문·다리 난간도 조각 단독으로만 봤다.
- 실제 게임 창에서 생성 마을, 지붕이 걷히는 실내, 문 열림.
- 소재별 라이선스 표기(사이트 전체 CC0 선언으로만 확인).
- RTX 2060 한 대 밖의 성능.

## 더 가려면 사용자가 정할 것

1. 이 방향으로 갈지. 간다면 실내 가구 60여 종, 보관함, 아이템, 물도 같은 방식으로 다시 만들어야 그림체가 하나가 된다.
2. 조명. 사진 텍스처는 지금 조명에서 밋밋하다. 노멀맵 켜기(+0.05~0.10ms), 유리 반사, 어두운 분위기 수치 조정 가운데 무엇을 할지.
3. 모서리 기둥·문 위 외벽 조각을 게임 쪽에 추가할지(지금은 조각 규칙을 바꾸지 않았다).

### 사용자가 받아 주면 좋을 것

이번에는 로그인이 필요한 사이트를 둘러보지 않아서 추천할 소재가 없다. 방향이 정해지면 유리·트레일러 금속판·세로 울타리 판자 텍스처와 사진 스캔 나무를 찾아 이름·주소·라이선스를 적어 드리겠다.

## 방향 변경: 실제 부산 지도 (2026-11-30)

작업 막바지에 조정자가 전한 사용자 결정:

> "실제 부산 지도"

(기준 위치는 남구 용호동. 부산 지도 자체는 별도 조사 작업이 계획한다. 이 작업에서는 부산 전용 건물을 새로 만들지 않는다.)

이 작업의 범위·방법·브랜치는 그대로 두고 남은 조각의 우선순위만 바꾼다. 먼저: 한국 도시에 맞는 것(`apartment_panel`+창, `bricks`, `roof_flat`, `roof_apartment`, 바닥, 땅, 아스팔트 도로와 보도). 나중: `trailer_metal`, `cabin_logs`, `roof_trailer`(시간이 모자라면 건너뜀). 텍스처는 CC0에 맞는 것이 있으면 한국 도시 재질(낡은 콘크리트, 칠한 미장, 붉은 벽돌, 차선이 있는 아스팔트) 쪽으로 고른다.

이 지시가 왔을 때의 상태와 그 뒤에 한 일:

- 조각 53개는 이미 모두 만들어져 있었다. 먼저 하라는 조각(아파트 패널과 창, 벽돌 더미, 평지붕, 아파트 지붕, 바닥 셋, 땅, 아스팔트, 보도)은 전부 들어 있다. 나중으로 미루라는 트레일러·통나무 조각도 이미 만들어져 있어서 그대로 두었고, 더 다듬지 않았다. 직접 본 평가에서 가장 약하다고 적은 것이 마침 트레일러 외벽이다.
- 이미 고른 텍스처 가운데 한국 도시에 맞는 것: 얼룩진 칠 미장(`panel`, Poly Haven painted_plaster_wall), 붉은 벽돌(`brick`, Bricks097), 얼룩 콘크리트(`concrete`, Concrete040), 금 간 아스팔트(`asphalt`, Asphalt027C), 보도 블록(`sidewalk`, PavingStones136), 역청 평지붕(`roof_tar`, Poly Haven bitumen).
- 하지 않은 것: 차선이 그려진 아스팔트. 지금 도로는 셀 가장자리의 사각형 띠에 월드 좌표로 텍스처를 까는 방식이라, 차선 텍스처를 쓰려면 띠마다 방향과 중심선을 맞추는 코드가 따로 필요하다. 부산 지도의 도로 구조가 정해진 뒤에 하는 편이 맞아서 남겼다.
- 미국식 판자집(`house_siding`), 박공 기와지붕, 흰 말뚝 울타리, 우편함은 부산 주택가와 맞지 않는다. 이번 그림의 주인공이 그 조각들이라는 점을 감안하고 봐야 한다. 부산 쪽으로 가면 다세대·빌라(붉은 벽돌 + 평지붕 + 옥상 난간), 아파트 패널, 콘크리트 블록 담이 주가 되고, 이 조각들은 지금 세트에 있다([street_villa_realpilot.png](../art/samples/realpilot/env/street_villa_realpilot.png), [street_apartment_realpilot.png](../art/samples/realpilot/env/street_apartment_realpilot.png)).
