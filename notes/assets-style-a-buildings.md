# 그림체 A 건물 장식

## 2026-11-29

> "게임의 건물, npc, 등등 에셋들을 블렌더로 만들어줄래m"
>
> "A스타일로 가자"
>
> "고칠 점은 없고 모든 모델들 다 작업해"

기준은 `art-buildings`의 `bd5f7ae`다. 기존 A의 단색 팔레트와 따뜻한 주광·차가운 보조광을 사용했다. 실물 소품은 1 Blender 단위가 1m다. 지붕과 바닥은 클라이언트가 건물 너비와 깊이에 맞춰 늘릴 수 있도록 수평 1 × 1m로 내보냈다.

| 모델 | 개수 | GLB 이름 |
| --- | ---: | --- |
| 지붕 | 3 | `roof_gable`, `roof_gable_slate`, `roof_flat` |
| 바닥 | 3 | `floor_wood`, `floor_tile`, `floor_concrete` |
| 집 | 5 | `bed`, `table`, `chair`, `sofa`, `kitchen` |
| 마트·가게·총포상 | 6 | `market_shelf`, `checkout`, `cart`, `display_case`, `counter`, `wall_display` |
| 경찰·소방 | 5 | `desk`, `lockers`, `bars`, `fire_engine`, `hose_rack` |
| 공장·자재창고 | 6 | `machine`, `conveyor`, `drums`, `lumber`, `bricks`, `shelf` |
| 약국·주유소 | 4 | `medicine_shelf`, `pharmacy_counter`, `pump`, `canopy` |
| 학교·교회·병원·진료소 | 6 | `school_desk`, `board`, `pew`, `altar`, `clinic_bed`, `curtain` |
| 창고·농가·헛간 | 3 | `stacked_boxes`, `hay_bales`, `pen` |

- `BuildingDecorLayout`이 시드와 건물 ID로 배치를 정한다. 문 양쪽과 보관함의 접근 타일, 실제 안벽과 양쪽 안벽으로 둘러싸인 학교·경찰서·병원의 복도를 읽는다. 바깥문에서 안문과 각 보관함으로 이어지는 경로를 확보한다. GLB의 실제 가로 크기와 여유 폭을 적용해 들어갈 공간을 검사하므로 작은 방에서는 일부 소품을 생략한다.
- 집·농가·헛간·간이 창고·교회에는 긴 변을 따라 박공을 얹고 그 밖의 건물에는 평지붕을 얹는다. 시작 마을은 배포된 손 맵 정의를 사용한다. 복제된 완성 문이 도면과 맞으면 해당 건물을 표시한다. 손 맵은 기존 바닥 모델을 사용한다. 주유기는 정문 통로 옆에 여유 폭이 있는 주유소에 차양과 함께 배치한다.
- 화면 설정으로 지붕은 기본 반경 3셀, 바닥과 소품은 반경 1셀을 택했다. 반경은 셀 좌표의 두 축 중 큰 거리다. 지붕은 출입 시 개별로 숨길 수 있고 바닥판과 소품은 셀·모델별 MultiMesh로 묶는다. 지붕은 지형과 같은 기본 프레임당 2셀 상한, 세부 배치는 프레임당 2단계 상한을 사용한다. 작업을 새로 시작할 때 2ms를 넘겼으면 다음 프레임으로 넘긴다. 이미 시작한 건물의 배치나 메시 읽기 하나는 그보다 길 수 있다. 장식 모델이 빠진 경우 해당 모델 표시를 생략한다.

## 견본

`art/samples/assets_style_a_buildings/`에 PNG 여섯 장을 기록했다. 첫 네 장은 시드 777의 생성 평면과 손 맵 차고를 지붕 없는 평면으로 보여 준다. 다섯째는 같은 시드의 마을 네 블록이다. 여섯째는 실제 Windows Vulkan 게임 창에서 시작 마을 `house_a`에 다가갔을 때와 문을 열고 들어간 뒤의 1280 × 720 프레임을 나란히 놓았다.

| 파일 | 확인한 내용 |
| --- | --- |
| `01_homes_and_farms.png` | 집의 침대·주방·소파·식탁, 농가의 건초, 헛간 울타리, 창고 선반 |
| `02_shops_and_services.png` | 마트 진열대·계산대·카트, 총포상 진열장, 약국 선반, 주유소 차양 |
| `03_public_buildings.png` | 경찰서 복도와 창살, 붉은 소방차, 학교 책상 줄, 교회 긴 의자 |
| `04_industry_and_health.png` | 공장 컨베이어와 드럼통, 목재·벽돌 더미, 병실 침대와 커튼 |
| `05_roofed_town.png` | 네 블록에 실제로 생성된 집들의 박공과 상업 건물 평지붕 |
| `06_gameplay_roof.png` | 바깥에서 보이는 적갈색 박공과, 들어가서 지붕이 숨은 뒤 드러나는 바닥·식탁·의자 |

견본을 다시 만들려면 Windows에서 `ZSS_BUILDING_DECOR_LAYOUTS=res://build/style_a_building_layouts.json`을 지정하고 `building_decor_visuals` 테스트를 실행한다. 이어 저장소 루트에서 Blender를 실행한다.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a_buildings.py -- --layouts build/style_a_building_layouts.json
```

## 검사와 CPU 측정

- Blender 5.3.0에서 GLB 41개를 다시 불러와 모델당 메시와 재질 각 하나, 평평한 면 법선과 정점 색, 크기와 텍스처 유무를 확인했다. 전체 8,012 삼각형이다. 소방차는 폭 1.851m, 길이 3.591m, 높이 1.899m다. 여섯 PNG를 직접 열었다.
- Godot 4.7.2 헤드리스 import는 종료 코드 0이다. 관련 화면·지형 통합 테스트와 `project_scripts_compile`은 11개 파일에서 98개 모두 통과했다. Windows 루트 인증서 저장소 읽기 오류로 `tools/run_tests.sh`는 종료 코드 1을 반환했다. 검사 로그에 `resources still in use`는 없었다.
- 시드 777의 가장 큰 생성 마을 중심인 셀 (23, -2)에서 반경 3셀의 장식을 독립 프로세스로 구성했다. CPU 작업 합계 80.684ms, 46 업데이트, 최대 3.434ms였다. 49셀에 지붕 148개, 바닥 24개, 소품 119개를 만들었다. 바닥과 소품은 51개 MultiMesh로 묶였다. 관련 통합 테스트 뒤 같은 측정을 반복해 모델이 이미 메모리에 있을 때 합계 27.498ms, 25 업데이트, 최대 2.364ms를 기록했다.
- 실제 게임 창에서는 복제된 문을 열고 집 안에 들어갔을 때 해당 지붕이 숨는 것을 확인했다. GPU 프레임 비용과 장시간 이동 중 프레임 시간은 측정하지 않았다. 전체 `tools/check.sh` 검사는 조정자에게 남긴다.
