# 그림체 A 아이템 모델

## 2026-11-29

- 사용자 요청 "게임의 건물, npc, 등등 에셋들을 블렌더로 만들어줄래m"
- 사용자 결정 "A스타일로 가자"
- 사용자 요청 "고칠 점은 없고 모든 모델들 다 작업해"

전용 GLB는 `assets/models/style_a/items/<definition_id>.glb`에 있다. Blender 1 단위 = 1m다. 식품의 생것과 익힌 것은 면 색과 실루엣으로 구분했고, 음료는 병·캔·팩·보온병 모양을 사용했다. 전투식량은 올리브색 봉지, 시험용 물건은 황토색 토큰으로 표현했다. 목재는 약 1m 길이의 판재 묶음, 못은 소포장 위에 놓인 세 개, 치료제는 6.9cm 병으로 표현했다.

### 손에 드는 근접 무기

- `melee_*` 21개와 `dev_melee_pipe`는 손잡이 끝의 중심이 로컬 원점이고 날·머리 방향은 **GLB와 Godot의 +Y**다. Blender에서 다시 가져오면 길이 방향은 +Z다. art-actors에서는 손 본이나 소켓의 회전·오프셋으로 손에 맞춘다.
- 바닥에서는 Godot의 로컬 X축으로 −90° 돌려 눕히고, 수평 바운딩 박스 중심과 바닥 높이를 서버 위치와 표시 지형에 맞춘다. 전용 GLB를 쓸 수 없으면 기존 분류 대표 모양을 찾고, 그것도 없으면 기존 상자를 그린다.
- 다른 소품의 원점은 바닥 중앙이다. 네 장의 Blender 진열 그림은 세부 비교를 위해 물건별 배율을 조절했다.

### 모델 목록

| 묶음 | 개수 | 정의 ID |
| --- | ---: | --- |
| F-1 음식 | 19 | `raw_meat`, `grilled_meat`, `raw_fish`, `grilled_fish`, `raw_egg`, `boiled_egg`, `raw_potato`, `baked_potato`, `fruit`, `vegetable`, `bread`, `rice`, `flour`, `instant_ramen`, `snack_chips`, `chocolate_bar`, `canned_beans`, `canned_fruit`, `canned_tuna` |
| F-1 음료 | 9 | `dirty_water`, `boiled_water`, `milk`, `juice`, `soda`, `energy_drink`, `coffee`, `tea`, `alcohol` |
| F-3 근접 무기 | 21 | `melee_kitchen_knife`, `melee_hunting_knife`, `melee_machete`, `melee_katana`, `melee_sickle`, `melee_spear`, `melee_hatchet`, `melee_fire_axe`, `melee_hammer`, `melee_sledgehammer`, `melee_pickaxe`, `melee_shovel`, `melee_chainsaw`, `melee_crowbar`, `melee_wrench`, `melee_baton`, `melee_stun_baton`, `melee_wooden_bat`, `melee_metal_bat`, `melee_nail_bat`, `melee_barbed_wire_bat` |
| 개발용 | 8 | `dev_water_bottle`, `dev_food_ration`, `dev_melee_pipe`, `dev_bandage`, `dev_cure`, `dev_wood`, `dev_nails`, `dev_test_item` |

### 검증

- Blender 5.3.0에서 57개를 다시 가져와 단일 메시·표면, 정점 색, UV 없음, 원점과 크기를 검사했다. 모델당 54~852개, 합계 12,084개 삼각형이며 GLB 총용량은 약 0.91MB다. 생수병 높이는 0.217m, 쇠파이프 길이는 0.675m, 창 길이는 1.728m다.
- `art/samples/assets_style_a_items/`의 1600×900 견본 네 장을 직접 열었다. 음식은 생선·고기의 생것과 구운 형태를, 음료는 병·팩·캔·보온병을, 무기는 날·공구 머리·방망이 변형을, 물자는 붕대·병·판재·못 포장을 확인했다. 견본 폴더는 `.gdignore`로 제외한다.
- Godot 4.7.2 `--headless --import --path .` 종료 코드 0. `tools/run_tests.sh --files=ground_transfer_presentation,ground_transfer_view,client_batch_measure,project_scripts_compile`에서 테스트 16개가 모두 통과했다. Windows 루트 인증서 저장소 읽기 실패를 검사 스크립트가 감지해 스크립트 자체는 종료 코드 1을 반환했다. 두 로그에 `resources still in use` 메시지는 없었다.
- 헤드리스 혼합 시나리오에서 300개 아이템·100개 좀비·370개 구조물 갱신 중앙값이 개별 노드 15.283ms, 현재 배치 8.321ms였다. 전용 모델 종류가 늘면 MultiMesh 배치 수도 늘어나므로 혼합 루팅이 많은 실제 장면의 GPU 프레임 시간은 별도 확인이 필요하다.
- `tools/capture_view.gd`로 로컬 서버에 접속한 Windows Vulkan 게임 창을 1280×720으로 캡처했다. 길 위의 생수병·전투식량·눕힌 쇠파이프와 오른쪽의 판재를 확인했다. `art/samples/assets_style_a_items/gameplay_start.png`에 있다.
- 인벤토리 HUD는 한 개의 텍스트 Label로 스택을 표시한다. 같은 GLB를 직교 카메라에서 투명 배경으로 렌더하면 소형 PNG 아이콘에 쓸 수 있으며, 인벤토리에서 표시하려면 행별 이미지 영역이 필요하다.

### 다시 만들기

`blender --background --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a_items.py`를 실행한다. 뒤에 `-- --verify-only`를 붙이면 기존 GLB와 PNG를 검사한다.
