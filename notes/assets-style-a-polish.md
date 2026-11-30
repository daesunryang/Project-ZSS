# 그림체 A 에셋 다듬기

## 2026-11-30

> "에셋 그래픽 codex랑 작업해서 좀 더 다듬어봐 각진 부분 없애고 좀 더 어두운 분위기로"
>
> "현실적인 느낌이 있으면 좋을 것 같아"
>
> "A스타일로 가자"
>
> "고칠 점은 없고 모든 모델들 다 작업해"

기준은 `art-polish`의 `3236d92`다. 그림체 A의 낮은 폴리곤 수, 텍스처 없는 단색 정점 팔레트, 정적 모델의 단일 표면을 유지했다. 캐릭터는 몸통과 팔다리 단면 변을 2개씩 늘렸다. 수관은 끝을 뭉툭하게 하고, 덤불과 바위는 곡면 음영과 윤곽을 다듬었다. 건축 조각과 가구는 큰 모서리 위주로 1세그먼트 모따기를 새겼다. 목표 폭은 모델 좌표에서 0.01~0.04m다. 얇은 판이나 속이 빈 파이프 입구는 겹침을 피하도록 더 좁게 잡았다. 정적 하드서피스에는 각도 기반 음영과 가중 법선을 사용했다. 기존 스킨 가중치와 애니메이션 클립 이름을 확인했다.

바닥 부근 외장에는 흙빛이, 처마에는 회녹색 퇴색이 섞이도록 기존 정점 색을 구웠다. 피부, 작업복 반사띠, 약품·음료 라벨에는 대비를 조금 더 남겼다. 기본 거칠기는 0.92, 금속성은 0이다. 맨금속으로 표현한 파이프·쇠지렛대·렌치에는 약하게 0.16을 지정했다. 색은 단일 표면 안에서 유지했다.

## 표시 설정

[data/tuning/environment_mood_settings.tres](../data/tuning/environment_mood_settings.tres)를 편집하면 아래 값을 조절할 수 있다. [scripts/presentation/client_view.gd](../scripts/presentation/client_view.gd)의 준비 코드 3줄이 환경 Resource의 방향광 값을 기존 Sun 노드에 적용한다.

| 설정 | 기본값 |
| --- | --- |
| 태양 색과 에너지 | RGB (0.88, 0.93, 1.0), 0.72 |
| 태양 그림자 불투명도 | 0.64 |
| 환경광 색과 에너지 | RGB (0.82, 0.87, 0.94), 0.51 |
| 하늘 상단과 지평선 | RGB (0.37, 0.42, 0.47), (0.54, 0.57, 0.58) |
| 톤매핑과 노출 | ACES, 0.94 |
| 거리 안개 | fog_enabled = true, 22~130m, 최대 농도 0.30, 곡선 1.2, RGB (0.46, 0.51, 0.54) |
| SSAO | ssao_enabled = true, 반경 0.85, 강도 0.60 |

[data/tuning/terrain_presentation_settings.tres](../data/tuning/terrain_presentation_settings.tres)는 물 (0.28, 0.36, 0.38), 다리 (0.46, 0.39, 0.33), 길 (0.48, 0.45, 0.39), 숲 (0.35, 0.39, 0.30), 들 (0.47, 0.49, 0.37), 마을 (0.43, 0.44, 0.40), 예비 나무 줄기 (0.29, 0.25, 0.21)와 수관 (0.23, 0.30, 0.22)을 쓴다. [data/tuning/client_presentation_settings.tres](../data/tuning/client_presentation_settings.tres)의 바탕 지면은 (0.41, 0.45, 0.34)다. 미술 설정값은 확인용 기본값이다.

## 삼각형 수

GLB의 삼각형 인덱스 수를 3으로 나누고 메시와 표면에 걸쳐 합산했다. 사람 GLB는 가져올 수 있는 모든 의상 부품을 포함한다. 건물·가구와 주거 모델의 경로는 모두 `buildings/`다. 157개 전부 바뀌었고, 각 모델이 기준의 2배 이하다.

| 묶음 | 개수 | 이전 | 이후 | 최대 배율 |
| --- | ---: | ---: | ---: | ---: |
| 기본 모델 | 25 | 6,487 | 11,175 | 2.00× |
| 캐릭터 변형 | 8 | 13,312 | 20,284 | 1.59× |
| 건물·가구 | 41 | 8,012 | 14,600 | 2.00× |
| 주거 모델 | 26 | 2,814 | 4,838 | 2.00× |
| 전용 아이템 | 57 | 12,084 | 17,896 | 1.78× |
| 합계 | 157 | 42,709 | 68,793 | 2.00× |

### 기본 모델

| 모델 | 이전 | 이후 |
| --- | ---: | ---: |
| `bridge_rail.glb` | 48 | 96 |
| `bush.glb` | 320 | 328 |
| `dev_cabinet.glb` | 168 | 336 |
| `dev_crate.glb` | 144 | 288 |
| `dev_door.glb` | 96 | 192 |
| `dev_floor.glb` | 72 | 144 |
| `dev_storage_box.glb` | 648 | 1,296 |
| `dev_storage_box_container.glb` | 648 | 1,296 |
| `dev_wall.glb` | 48 | 96 |
| `door_leaf.glb` | 168 | 336 |
| `item_axe.glb` | 48 | 96 |
| `item_bandage.glb` | 48 | 96 |
| `item_bat.glb` | 56 | 88 |
| `item_blade.glb` | 40 | 72 |
| `item_bottle.glb` | 116 | 176 |
| `item_can.glb` | 96 | 146 |
| `item_pipe.glb` | 72 | 120 |
| `item_ration.glb` | 56 | 104 |
| `person.glb` | 2,084 | 3,288 |
| `rock.glb` | 64 | 106 |
| `roof_tile.glb` | 60 | 116 |
| `tree_broadleaf.glb` | 272 | 480 |
| `tree_conifer.glb` | 172 | 332 |
| `window_wall.glb` | 156 | 308 |
| `zombie.glb` | 787 | 1,239 |

### 캐릭터 변형

| 모델 | 이전 | 이후 |
| --- | ---: | ---: |
| `actors/delivery.glb` | 1,185 | 1,697 |
| `actors/firefighter.glb` | 1,133 | 1,651 |
| `actors/patient.glb` | 1,037 | 1,485 |
| `actors/person.glb` | 5,515 | 8,791 |
| `actors/police.glb` | 1,129 | 1,609 |
| `actors/student.glb` | 1,202 | 1,862 |
| `actors/suit.glb` | 1,014 | 1,604 |
| `actors/workwear.glb` | 1,097 | 1,585 |

### 건물·가구

| 모델 | 이전 | 이후 |
| --- | ---: | ---: |
| `buildings/altar.glb` | 116 | 228 |
| `buildings/bars.glb` | 312 | 560 |
| `buildings/bed.glb` | 108 | 216 |
| `buildings/board.glb` | 120 | 240 |
| `buildings/bricks.glb` | 516 | 1,032 |
| `buildings/canopy.glb` | 48 | 96 |
| `buildings/cart.glb` | 520 | 1,040 |
| `buildings/chair.glb` | 96 | 192 |
| `buildings/checkout.glb` | 72 | 144 |
| `buildings/clinic_bed.glb` | 120 | 232 |
| `buildings/conveyor.glb` | 364 | 664 |
| `buildings/counter.glb` | 36 | 72 |
| `buildings/curtain.glb` | 220 | 436 |
| `buildings/desk.glb` | 96 | 192 |
| `buildings/display_case.glb` | 96 | 192 |
| `buildings/drums.glb` | 480 | 720 |
| `buildings/fire_engine.glb` | 732 | 1,300 |
| `buildings/floor_concrete.glb` | 12 | 20 |
| `buildings/floor_tile.glb` | 660 | 692 |
| `buildings/floor_wood.glb` | 132 | 164 |
| `buildings/hay_bales.glb` | 144 | 288 |
| `buildings/hose_rack.glb` | 204 | 404 |
| `buildings/kitchen.glb` | 288 | 576 |
| `buildings/lockers.glb` | 192 | 384 |
| `buildings/lumber.glb` | 204 | 408 |
| `buildings/machine.glb` | 144 | 288 |
| `buildings/market_shelf.glb` | 288 | 576 |
| `buildings/medicine_shelf.glb` | 288 | 576 |
| `buildings/pen.glb` | 72 | 144 |
| `buildings/pew.glb` | 96 | 192 |
| `buildings/pharmacy_counter.glb` | 36 | 72 |
| `buildings/pump.glb` | 128 | 256 |
| `buildings/roof_flat.glb` | 72 | 108 |
| `buildings/roof_gable.glb` | 92 | 134 |
| `buildings/roof_gable_slate.glb` | 92 | 134 |
| `buildings/school_desk.glb` | 180 | 356 |
| `buildings/shelf.glb` | 168 | 336 |
| `buildings/sofa.glb` | 144 | 288 |
| `buildings/stacked_boxes.glb` | 144 | 288 |
| `buildings/table.glb` | 72 | 144 |
| `buildings/wall_display.glb` | 108 | 216 |

### 주거 모델

| 모델 | 이전 | 이후 |
| --- | ---: | ---: |
| `buildings/apartment_panel.glb` | 20 | 34 |
| `buildings/apartment_panel_window.glb` | 68 | 106 |
| `buildings/cabin_logs.glb` | 56 | 58 |
| `buildings/cabin_logs_window.glb` | 104 | 156 |
| `buildings/cabin_stove.glb` | 160 | 320 |
| `buildings/house_siding.glb` | 22 | 24 |
| `buildings/house_siding_window.glb` | 70 | 108 |
| `buildings/repair_car.glb` | 390 | 638 |
| `buildings/repair_roller_door.glb` | 168 | 336 |
| `buildings/roof_apartment.glb` | 132 | 204 |
| `buildings/roof_trailer.glb` | 64 | 96 |
| `buildings/roof_villa.glb` | 48 | 68 |
| `buildings/tool_rack.glb` | 180 | 356 |
| `buildings/trailer_bed.glb` | 96 | 192 |
| `buildings/trailer_kitchen.glb` | 152 | 302 |
| `buildings/trailer_metal.glb` | 32 | 50 |
| `buildings/trailer_metal_window.glb` | 80 | 126 |
| `buildings/trailer_running_gear.glb` | 284 | 484 |
| `buildings/trailer_step.glb` | 84 | 164 |
| `buildings/trailer_table.glb` | 104 | 208 |
| `buildings/villa_brick.glb` | 112 | 146 |
| `buildings/villa_brick_window.glb` | 160 | 242 |
| `buildings/villa_parapet.glb` | 36 | 72 |
| `buildings/workbench.glb` | 120 | 240 |
| `buildings/workshop_metal.glb` | 12 | 14 |
| `buildings/workshop_metal_window.glb` | 60 | 94 |

### 전용 아이템

| 모델 | 이전 | 이후 |
| --- | ---: | ---: |
| `items/alcohol.glb` | 96 | 152 |
| `items/baked_potato.glb` | 90 | 156 |
| `items/boiled_egg.glb` | 172 | 202 |
| `items/boiled_water.glb` | 288 | 408 |
| `items/bread.glb` | 112 | 168 |
| `items/canned_beans.glb` | 189 | 273 |
| `items/canned_fruit.glb` | 194 | 270 |
| `items/canned_tuna.glb` | 189 | 273 |
| `items/chocolate_bar.glb` | 296 | 512 |
| `items/coffee.glb` | 189 | 261 |
| `items/dev_bandage.glb` | 228 | 340 |
| `items/dev_cure.glb` | 188 | 266 |
| `items/dev_food_ration.glb` | 108 | 192 |
| `items/dev_melee_pipe.glb` | 120 | 200 |
| `items/dev_nails.glb` | 324 | 516 |
| `items/dev_test_item.glb` | 140 | 204 |
| `items/dev_water_bottle.glb` | 292 | 404 |
| `items/dev_wood.glb` | 132 | 228 |
| `items/dirty_water.glb` | 152 | 216 |
| `items/energy_drink.glb` | 188 | 272 |
| `items/flour.glb` | 144 | 240 |
| `items/fruit.glb` | 138 | 206 |
| `items/grilled_fish.glb` | 146 | 222 |
| `items/grilled_meat.glb` | 86 | 138 |
| `items/instant_ramen.glb` | 168 | 248 |
| `items/juice.glb` | 54 | 94 |
| `items/melee_barbed_wire_bat.glb` | 852 | 1,196 |
| `items/melee_baton.glb` | 280 | 390 |
| `items/melee_chainsaw.glb` | 660 | 996 |
| `items/melee_crowbar.glb` | 178 | 290 |
| `items/melee_fire_axe.glb` | 260 | 394 |
| `items/melee_hammer.glb` | 300 | 460 |
| `items/melee_hatchet.glb` | 92 | 136 |
| `items/melee_hunting_knife.glb` | 128 | 210 |
| `items/melee_katana.glb` | 268 | 384 |
| `items/melee_kitchen_knife.glb` | 116 | 176 |
| `items/melee_machete.glb` | 128 | 196 |
| `items/melee_metal_bat.glb` | 420 | 584 |
| `items/melee_nail_bat.glb` | 404 | 562 |
| `items/melee_pickaxe.glb` | 288 | 430 |
| `items/melee_shovel.glb` | 160 | 256 |
| `items/melee_sickle.glb` | 306 | 446 |
| `items/melee_sledgehammer.glb` | 328 | 456 |
| `items/melee_spear.glb` | 202 | 298 |
| `items/melee_stun_baton.glb` | 332 | 460 |
| `items/melee_wooden_bat.glb` | 308 | 436 |
| `items/melee_wrench.glb` | 184 | 282 |
| `items/milk.glb` | 54 | 94 |
| `items/raw_egg.glb` | 96 | 110 |
| `items/raw_fish.glb` | 146 | 214 |
| `items/raw_meat.glb` | 138 | 210 |
| `items/raw_potato.glb` | 112 | 160 |
| `items/rice.glb` | 156 | 244 |
| `items/snack_chips.glb` | 108 | 160 |
| `items/soda.glb` | 189 | 273 |
| `items/tea.glb` | 220 | 304 |
| `items/vegetable.glb` | 248 | 428 |

## 검사와 비교 화면

- Blender 5.3.0에서 생성기 다섯 개를 실행했다. 모두 종료 코드 0이다. GLB를 다시 가져와 메시, 재질, 정점 색과 치수, 캐릭터 뼈·클립, 무기 방향과 원점을 검사했다. GLB의 인덱스와 스킨 가중치를 별도로 비교했고 새 영면적 삼각형, 비정상 법선, 텍스처를 발견하지 않았다.
- Godot 4.7.2 헤드리스 import는 종료 코드 0이다. 편집기 시작 때 Windows 루트 인증서 저장소를 읽을 수 없다는 메시지가 있었고, 실행 검사에는 임시 사본에서 로컬 Node.js의 CA 번들을 지정했다. tools/run_tests.sh --files=visual,presentation,terrain,project_scripts_compile,combat_feel,test_tiers 실행 결과는 17개 파일에서 152개 통과, 실패 0, 종료 코드 0이다. 리소스 누수 메시지는 없었다.
- 시드 777의 마을 셀 검사는 반경 3셀에서 지붕 187채·조각 547개를 배치 73개로 그렸다. GLB 총 삼각형은 증가했다. 조밀한 마을에서의 GPU 프레임 시간과 SSAO 비용은 측정하지 않았다. 가독성과 프레임 시간을 함께 확인하면서 fog_enabled와 ssao_enabled를 따로 끌 수 있다.
- Vulkan Forward+에서 1600×900 화면을 열었다. 주택가·트레일러·인물은 고정 카메라의 비교 장면이며, 접속 장면은 tools/capture_view.gd를 사용했고, 이후 화면은 기준 저장 사본에서 같은 캐릭터로 접속해 찍었다. 그림의 밝기와 현실감은 사용자가 확정한다. 전체 tools/check.sh는 조정자가 실행한다.

| 비교 | 이전 | 이후 | 열어서 확인한 내용 |
| --- | --- | --- | --- |
| 주택가 거리 | [이전](../art/samples/assets_style_a/polish_before_street.png) | [이후](../art/samples/assets_style_a/polish_after_street.png) | 도로와 지붕 색이 차분해지고 먼 수관은 옅어졌다. 가까운 문과 두 캐릭터는 구분된다. |
| 트레일러 파크 | [이전](../art/samples/assets_style_a/polish_before_trailer_park.png) | [이후](../art/samples/assets_style_a/polish_after_trailer_park.png) | 창틀, 출입 계단과 바퀴, 절개 실내의 침대와 주방이 보인다. |
| 사람·좀비 근접 | [이전](../art/samples/assets_style_a/polish_before_actors.png) | [이후](../art/samples/assets_style_a/polish_after_actors.png) | 어깨와 팔의 음영이 부드러워졌다. 사람의 작업복과 좀비 피부·자세가 다르고, 물병과 붕대가 길 위에서 보인다. |
| 실제 접속 | [이전](../art/samples/assets_style_a/polish_before_gameplay.png) | [이후](../art/samples/assets_style_a/polish_after_gameplay.png) | 시작 지점의 플레이어, 문, 아이템 라벨이 구분된다. 로컬 서버와 클라이언트는 종료 코드 0이다. |

## 2026-11-30 추가 조정

> "더 어둡게"

해가 거의 들지 않는 짙은 흐린 날을 기준으로 기본 환경을 조정했다. 직접광과 노출을 낮추고, 근거리의 문과 인물에 음영이 남도록 환경광을 유지했다. 지평선과 거리 안개는 어두운 회청색으로 바꿨다. 지면과 길의 채도를 낮추고 명암을 눌렀다. 모델, 삼각형 수, 이름표와 아이템 라벨의 설정은 그대로다.

| 설정 | 이전 | 변경 |
| --- | --- | --- |
| 태양 에너지 | 0.72 | 0.52 |
| 태양 그림자 불투명도 | 0.64 | 0.76 |
| 환경광 RGB / 에너지 | (0.82, 0.87, 0.94) / 0.51 | (0.78, 0.84, 0.92) / 0.40 |
| ACES 노출 | 0.94 | 0.82 |
| 하늘 위쪽 / 지평선 RGB | (0.37, 0.42, 0.47) / (0.54, 0.57, 0.58) | (0.24, 0.29, 0.35) / (0.37, 0.42, 0.48) |
| 하늘 재질의 지면 아래쪽 RGB | (0.28, 0.30, 0.30) | (0.19, 0.22, 0.25) |
| 안개 RGB / 거리 | (0.46, 0.51, 0.54) / 22–130m | (0.31, 0.37, 0.43) / 18–112m |
| 길 RGB | (0.48, 0.45, 0.39) | (0.43, 0.42, 0.38) |
| 숲 지면 RGB | (0.35, 0.39, 0.30) | (0.31, 0.35, 0.28) |
| 들 지면 RGB | (0.47, 0.49, 0.37) | (0.41, 0.44, 0.35) |
| 마을 지면 RGB | (0.43, 0.44, 0.40) | (0.38, 0.40, 0.38) |
| 바탕 지면 RGB | (0.41, 0.45, 0.34) | (0.36, 0.40, 0.32) |

안개 최대 농도 0.30과 곡선 1.2를 쓴다. `fog_enabled`와 `ssao_enabled`는 기본값 true이며 각각 끌 수 있다.

- Godot 4.7.2 Stable에서 `tools/run_tests.sh --files=visual,presentation,terrain,project_scripts_compile` 실행. 15개 파일, 138개 통과, 0개 실패, 종료 코드 0. 엔진 오류와 리소스 누수 메시지는 없었다.
- Windows Vulkan Forward+에서 1600×900 PNG 네 장을 열어 확인했다. 실제 접속 컷은 시작 지점의 기본 추적 카메라를 사용했고 로컬 서버와 클라이언트가 모두 종료 코드 0으로 끝났다. 이전 세 견본의 카메라 원본을 찾지 못해 PNG를 보고 구도를 맞췄다. 재구성한 구도에서는 이전·변경 설정을 동일한 카메라로 각각 렌더했다. 견본의 평균 화면 밝기 표본은 37–39%, 실제 접속 컷은 기존 캡처 대비 약 38% 낮아졌다.
- 추가 가독성 확인에서는 임시 로컬 서버가 시작 지점 앞에 좀비 두 마리를 배치했다. 실제 접속 화면에서 회색 피부, 옷, 기울어진 자세로 좀비가 플레이어 양옆에서 구분됐다.

| 화면 | 가독성 확인 |
| --- | --- |
| [주택가 거리](../art/samples/assets_style_a/polish_darker_street.png) | 먼 수관은 안개에 섞이고, 가까운 청록색 문과 두 인물은 구분된다. |
| [트레일러 파크](../art/samples/assets_style_a/polish_darker_trailer_park.png) | 창틀과 문, 출입 계단, 절개 실내의 침대·주방을 찾을 수 있다. |
| [인물 근접](../art/samples/assets_style_a/polish_darker_actors.png) | 플레이어와 배달복·환자복 좀비의 피부와 옷, 물병과 붕대가 구분된다. |
| [실제 접속](../art/samples/assets_style_a/polish_darker_gameplay.png) | 파란 옷과 이름표, 양쪽 문, 생수·전투식량·목재가 보인다. 쇠파이프 본체는 도로와 대비가 낮고 라벨과 양 끝으로 위치가 보인다. |
