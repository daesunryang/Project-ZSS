# F-17 총·부착물·탄약 3D 모델 (realpilot 2단계)

2026-12-12 · 브랜치 `f17-gun-art` · 기준 커밋 `8b42c77` · 작업자: Antigravity

## 사용자가 정한 것

> "총 종류를 그정도로 잡아두고 총 여러 모델을 만들자 그리고 능력치 다르게 하고, 부착물도 파밍해서 호환되는 총에 붙일 수 있게"
> "그림 모델은 antigravity랑 같이 작업해"
> 그림 선택: "이번에 모델까지"

(자동 검사·스크립트 검증 통과는 미술 승인이 아니다. 최종 그림·모양 승인은 사용자가 진열 그림을 보고 정한다.)

## 한 일

- 사실감 2단계(`realpilot`) 그림체로 총 35정(`gun_*`), 부착물 13개(`att_*`), 탄약 상자 6개(`ammo_*`), 총 **54개 GLB**를 Blender 5.3 배경 모드 스크립트로 생성·검증했다.
- 출력 위치: `assets/models/style_a/items/<ID>.glb` (총 54개, 합계 약 3.31 MB / 3,475,784 바이트). 기존 아이템 GLB 57개와 `.gd`/`.tres`/`.import` 파일은 건드리지 않았다.
- 같은 종류 안에서도 총열 길이·몸통 형태·손잡이·개머리판(또는 개머리 소켓용 stockless 뒤끝)·탄창 모양·재질(블루잉 강철·마모 강철·스테인리스·흑색/FDE/OD/회색 폴리머·고무·월넛/어두운 나무/밝은 자작나무·황동)이 서로 구분되도록 개별 설계했다. 실제 상표·로고·글자 각인은 넣지 않았다.
- 진열 그림 12장(`art/samples/guns/01_pistol.png` ~ `12_assembled_mixed.png`)과 빈 `.gdignore`를 생성하고, 12장을 모두 직접 열어 확인했다.
  - 1차 렌더 확인에서 발견한 결함(고전 소총·산탄총 7종의 개머리 목과 리시버 사이 1.5 cm 틈, 리볼버 상단 레일 들뜸, S308 하단 섀시 막대 단절, 선형 RGB 과노출로 인한 연한 색감, 진열표 텍스트 `[M M T U]` 오표기 및 일부 카드 겹침)을 모두 수정한 뒤 54개 GLB와 12장 진열 그림을 다시 생성·확인했다.

## 만든 방법

- 스크립트:
  - `tools/blender/realpilot_guns_kit.py`: `realpilot_env_furniture_kit.py`의 `G`와 `realpilot_env_furniture.py`의 `vnoise`/`mul`/`mix`/`grey`/`clamp3`를 재사용하고, 총기 전용 프리미티브(`prism`, `chamfer_prism`, `oct_loft`, 총구 내부 강선 홈을 판 `barrel`, 홈을 판 리볼버 실린더 `fluted_cylinder`, `picatinny_rail`, `trigger_group`, `iron_sights`, `magazine_box`, `bolt_handle`)와 PBR 재질·AO 굽기·GLB 원본 JSON 검사기(`inspect_glb`)·진열표 렌더러를 구현했다.
  - `tools/blender/realpilot_guns.py`: 54개 모델 정의·조립·내보내기·검증·진열 그림 12장 렌더링 진입점.
- 실행 명령 (저장소 루트):
  ```
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python tools/blender/realpilot_guns.py
  ```
- 기하·재질·음영:
  - 그룹별 진짜 Bevel 모디파이어(`0.8 mm` 세밀부, `1.6 mm` 몸통/슬라이드/탄창, `2.8 mm` 나무 개머리판/탄약 상자, `harden_normals=True`, `use_clamp_overlap=True`)와 원통부 스무스 셰이딩(`48°`)을 조합해 하나의 메시 오브젝트로 합쳤다.
  - 외부 이미지 텍스처 없이 GLB 내 PBR 값(`baseColorFactor`, `metallicFactor`, `roughnessFactor`)과 `COLOR_0` 정점 색만 사용한다. 모서리 금속 마모·나무결 잡음·그을음(`gun_wear`, 모델별 고정 시드)을 입힌 뒤 Cycles CPU AO(`48` 샘플, `seed=42`, `use_animated_seed=False`, 총·부착물은 바닥 없음 / 탄약 상자는 바닥 포함)를 정점 색에 곱해 재실행 시 결정론적으로 같은 결과를 낸다.
  - 탄약 상자 6종은 단일 표면(`rp_gun_ammo_box`)과 정점 색 띠(글자 없음)로 구성했다.
- 좌표·원점·소켓 규칙 (Godot/glTF +Y Up 기준):
  - 총구 방향 `−Z`, 위 `+Y`, 오른쪽 `+X` (Blender에서는 총구 `+Y`, 위 `+Z`, 오른쪽 `+X`로 모델링 후 `export_yup=True` 내보내기).
  - 총 원점은 권총 손잡이(또는 개머리판 목) 가운데·방아쇠 높이. 부착물 원점은 붙는 소켓 면. 탄약 상자 원점은 바닥 가운데(`min Y = 0`).
  - 소켓 Empty(`socket_muzzle`, `socket_top`, `socket_under`, `socket_magazine`, `socket_stock`)는 각 총의 계약 자리와 정확히 일치하는 이름만 회전 없음(항등 변환)으로 함께 내보냈고, 개머리판 자리(`S`)가 있는 5정(`gun_v9_compact`, `gun_t9_tactical`, `gun_c45_smg`, `gun_ars_short`, `gun_sgs_short`)은 개머리판 없이 뒤끝 마운트 블록만 그렸다.
  - `inspect_glb()`가 내보낸 GLB의 JSON 청크를 직접 파싱해 단일 메시 노드·`COLOR_0` 존재·이미지/텍스처 없음·삼각형 한도(총 3,000 / 부착물 1,200 / 탄약 400)·소켓 이름/회전·총구 `−Z` 방향을 자동 검증한다.

## 삼각형 수 및 크기 표 (Godot 기준 가로 W × 높이 H × 길이 L, 단위 m)

### 총기 35정 (한도 3,000 / 최대 1,750 / 합계 45,584)

| # | ID | 종류 | 탄 | 자리 | 삼각형 | 표면 수 | 크기 W × H × L (m) |
|---:|---|---|---|---:|---:|---:|---|
| 1 | `gun_p9_compact` | pistol | 9mm | M T U G | 970 | 6 | 0.028 × 0.138 × 0.190 |
| 2 | `gun_k17_service` | pistol | 9mm | M T U G | 962 | 6 | 0.031 × 0.156 × 0.231 |
| 3 | `gun_k45_military` | pistol | .45 | M T U G | 1,142 | 7 | 0.031 × 0.161 × 0.243 |
| 4 | `gun_ds9_target` | pistol | 9mm | M T U G | 1,134 | 7 | 0.034 × 0.169 × 0.271 |
| 5 | `gun_hx45_heavy` | pistol | .45 | T U G | 1,122 | 7 | 0.036 × 0.180 × 0.276 |
| 6 | `gun_r6_snub` | revolver | .357 | U | 1,290 | 5 | 0.038 × 0.139 × 0.183 |
| 7 | `gun_r6_service` | revolver | .357 | T U | 1,442 | 5 | 0.040 × 0.161 × 0.249 |
| 8 | `gun_r8_longbarrel` | revolver | .357 | M T U | 1,598 | 5 | 0.044 × 0.169 × 0.341 |
| 9 | `gun_rx_hunter` | revolver | .357 | T U | 1,570 | 5 | 0.046 × 0.174 × 0.363 |
| 10 | `gun_v9_compact` | smg | 9mm | M T U G S | 1,322 | 6 | 0.064 × 0.224 × 0.334 |
| 11 | `gun_t9_tactical` | smg | 9mm | M T U G S | 1,590 | 7 | 0.066 × 0.262 × 0.479 |
| 12 | `gun_c45_smg` | smg | .45 | M T U G S | 1,522 | 6 | 0.070 × 0.278 × 0.505 |
| 13 | `gun_q9_machine_pistol` | smg | 9mm | M U G | 1,130 | 6 | 0.035 × 0.250 × 0.297 |
| 14 | `gun_h7_bolt` | hunting_rifle | 7.62 | M T U | 1,222 | 7 | 0.082 × 0.178 × 1.080 |
| 15 | `gun_l9_lever` | hunting_rifle | 7.62 | T U | 1,506 | 6 | 0.041 × 0.172 × 0.970 |
| 16 | `gun_h30_semi` | hunting_rifle | 7.62 | M T U G | 1,418 | 8 | 0.064 × 0.178 × 1.040 |
| 17 | `gun_hm_mountain` | hunting_rifle | 7.62 | M T | 1,042 | 6 | 0.077 × 0.171 × 0.990 |
| 18 | `gun_c10_classic` | hunting_rifle | 7.62 | T U | 1,598 | 7 | 0.083 × 0.182 × 1.140 |
| 19 | `gun_s308_precision` | sniper_rifle | 7.62 | M T U G | 1,406 | 7 | 0.092 × 0.183 × 1.162 |
| 20 | `gun_s24_marksman` | sniper_rifle | 7.62 | M T U G | 1,430 | 8 | 0.066 × 0.229 × 1.092 |
| 21 | `gun_dr_semi_sniper` | sniper_rifle | 7.62 | M T G | 1,750 | 6 | 0.064 × 0.177 × 1.210 |
| 22 | `gun_tl_longshot` | sniper_rifle | 7.62 | M T U | 1,114 | 6 | 0.098 × 0.198 × 1.251 |
| 23 | `gun_cr7_carbine` | assault_rifle | 5.56 | M T U G | 1,374 | 6 | 0.043 × 0.258 × 0.840 |
| 24 | `gun_kr5_rifle` | assault_rifle | 5.56 | M T U G | 1,698 | 7 | 0.065 × 0.237 × 0.921 |
| 25 | `gun_bp3_bullpup` | assault_rifle | 5.56 | M T U G | 1,150 | 7 | 0.069 × 0.288 × 0.757 |
| 26 | `gun_ars_short` | assault_rifle | 5.56 | M T U G S | 1,274 | 6 | 0.067 × 0.245 × 0.508 |
| 27 | `gun_kr62_rifle` | assault_rifle | 7.62 | M T U G | 1,558 | 7 | 0.072 × 0.250 × 0.961 |
| 28 | `gun_sg6_pump` | pump_shotgun | 12ga | M T U | 1,226 | 8 | 0.046 × 0.183 × 1.020 |
| 29 | `gun_sg5_field` | pump_shotgun | 12ga | M T U | 1,218 | 8 | 0.043 × 0.186 × 1.160 |
| 30 | `gun_sgs_short` | pump_shotgun | 12ga | U S | 898 | 8 | 0.046 × 0.160 × 0.568 |
| 31 | `gun_sgt_tactical` | pump_shotgun | 12ga | T U | 1,612 | 10 | 0.060 × 0.171 × 0.950 |
| 32 | `gun_db_side_by_side` | double_shotgun | 12ga | (없음) | 1,028 | 8 | 0.046 × 0.180 × 1.120 |
| 33 | `gun_db_over_under` | double_shotgun | 12ga | T | 1,152 | 7 | 0.043 × 0.186 × 1.140 |
| 34 | `gun_db_sawn_off` | double_shotgun | 12ga | (없음) | 972 | 6 | 0.046 × 0.154 × 0.510 |
| 35 | `gun_db_coach` | double_shotgun | 12ga | U | 1,144 | 7 | 0.048 × 0.191 × 0.880 |

### 부착물 13개 (한도 1,200 / 최대 740 / 합계 5,000)

| # | ID | 자리 | 삼각형 | 표면 수 | 크기 W × H × L (m) |
|---:|---|---|---:|---:|---|
| 1 | `att_suppressor_pistol` | M | 306 | 3 | 0.033 × 0.033 × 0.148 |
| 2 | `att_suppressor_rifle` | M | 362 | 4 | 0.043 × 0.043 × 0.198 |
| 3 | `att_long_barrel` | M | 336 | 4 | 0.026 × 0.024 × 0.172 |
| 4 | `att_red_dot` | T | 288 | 5 | 0.035 × 0.047 × 0.054 |
| 5 | `att_scope_2x` | T | 572 | 5 | 0.047 × 0.065 × 0.126 |
| 6 | `att_scope_4x` | T | 672 | 3 | 0.050 × 0.071 × 0.222 |
| 7 | `att_scope_8x` | T | 740 | 3 | 0.062 × 0.082 × 0.316 |
| 8 | `att_vertical_grip` | U | 310 | 4 | 0.036 × 0.106 × 0.044 |
| 9 | `att_laser_sight` | U | 272 | 6 | 0.037 × 0.029 × 0.078 |
| 10 | `att_tactical_light` | U | 326 | 4 | 0.034 × 0.039 × 0.096 |
| 11 | `att_ext_mag_pistol` | G | 248 | 3 | 0.025 × 0.081 × 0.038 |
| 12 | `att_ext_mag_rifle` | G | 288 | 3 | 0.030 × 0.107 × 0.091 |
| 13 | `att_stock` | S | 280 | 5 | 0.041 × 0.128 × 0.248 |

### 탄약 상자 6개 (한도 400 / 최대 206 / 합계 1,236)

| # | ID | 삼각형 | 표면 수 | 크기 W × H × L (m) |
|---:|---|---:|---:|---|
| 1 | `ammo_9mm` | 206 | 1 | 0.112 × 0.033 × 0.065 |
| 2 | `ammo_45` | 206 | 1 | 0.128 × 0.039 × 0.075 |
| 3 | `ammo_357` | 206 | 1 | 0.122 × 0.045 × 0.071 |
| 4 | `ammo_556` | 206 | 1 | 0.136 × 0.069 × 0.061 |
| 5 | `ammo_762` | 206 | 1 | 0.162 × 0.081 × 0.069 |
| 6 | `ammo_12ga` | 206 | 1 | 0.120 × 0.069 × 0.121 |

## 진열 그림 (`art/samples/guns/`)

- 종류별 8장(옆모습, 같은 배율, ID 순서, 소켓 위치 주황 점 표시):
  - `01_pistol.png`, `02_revolver.png`, `03_smg.png`, `04_hunting_rifle.png`, `05_sniper_rifle.png`, `06_assault_rifle.png`, `07_pump_shotgun.png`, `08_double_shotgun.png`
- 부착물·탄약 2장:
  - `09_attachments.png`, `10_ammo.png`
- 내보낸 GLB 소켓에 부착물을 실제 결합해 찍은 2장:
  - `11_assembled_rifles.png` (CR-7 풀킷, AR-S 소음기·2배·수직손잡이·확장탄창·접이식개머리판, SG-S 전술조명·접이식개머리판)
  - `12_assembled_mixed.png` (P9 풀킷, T9 풀킷, S308 긴총열·8배·수직손잡이·확장탄창)

## 확인하지 못한 것

- Godot 4.7.2 에디터/게임 창 안에서의 실제 가져오기·렌더링·조명·캐릭터 손 본(bone) 결합 자세(지시서 규칙상 Godot 실행 금지로 미실행).
- `StyleAModels.mesh_for()`는 현재 `get_surface_count() == 1`인 메시만 수용하므로, 다중 재질 슬롯(3~10개)을 쓰는 총·부착물 GLB를 게임에서 읽을 때는 F-17 코드 쪽 로더(또는 `PackedScene` 직접 인스턴스)와 함께 검증해야 한다(탄약 상자 6종은 단일 표면).
- 모든 호환 총×부착물 조합 전수 시각 확인(대표 6정 21개 부착 조합은 `11_assembled_rifles.png`, `12_assembled_mixed.png`로 확인했고, 나머지 총은 주황 소켓 마커와 좌표 검증으로 확인).
- 사용자의 최종 미술 승인(그림 품질·실루엣 판단은 사용자 결정 사항).

---

# 2회차 수정 (2026-12-12, 조정자 검토 반영)

1회차 결과에 대한 조정자 검토(`ticket_f17_gun_art_round2.md`)를 반영해 **54개 GLB 전부 단일 표면(재질 1개)** 으로 통합하고, 진열 그림에서 지적된 형상·노멀·재질 결함을 모두 고쳤다. ID·소켓 이름·축·원점 규칙은 1회차와 동일하다.

## 2회차에서 고친 것

1. **단일 표면 통합 (`StyleAModels.mesh_for()` 규칙 충족)**:
   - 1회차의 총·부착물(표면 3~10개)은 바닥 아이템 묶음 그리기(`get_surface_count() == 1`)에서 탈락해 상자로 대체되는 문제가 있었다.
   - 54개 전부를 단일 재질 슬롯·단일 프리미티브로 합치고, 금속·폴리머·나무·고무·황동·광학 렌즈 색과 마모·나뭇결·체커링·Cycles AO를 모두 정점 색(`COLOR_0`)에 구웠다.
   - **단일 PBR 재질 값 선정 근거**:
     - 총기·부착물 48종(`rp_gun_palette`): `metallic = 0.25`, `roughness = 0.54`, `baseColorFactor = (1, 1, 1, 1)`. 한 메시에 강철·알루미늄(고금속성)과 폴리머·고무·기름 먹인 호두나무(비금속)가 함께 들어가므로, 금속성을 `0.25`로 잡아 나무·폴리머가 쇠처럼 번들거리지 않으면서 금속 부품이 조명 각도에 따라 은은한 방향성 하이라이트를 받게 했고, 거칠기 `0.54`로 반광 목재/블루잉 강철(`~0.45`)과 무광 폴리머(`~0.68`)의 중간 균형을 맞췄다. 금속 부품이 밋밋해지지 않도록 정점 색 단계에서 `steel_*`/`brass`의 경사 모서리 닳음(`+30%`), 윗면 하늘빛 하이라이트(`+10~17%`), 브러시드 결 잡음, 아랫면·홈 어두움(`0.76 × AO`)을 강화했다.
     - 탄약 상자 6종(`rp_gun_ammo_box`): `metallic = 0.0`, `roughness = 0.78` (무광 종이/골판지).
   - 자동 검증 `inspect_glb()`에 `len(primitives) == 1`, `len(materials) == 1`, `"COLOR_0" in attributes` 검사를 필수 조건으로 추가했다.
2. **노멀 깨짐(H30 탄창 반사 얼룩) 수정 및 진짜 Bevel 확대**:
   - 원인: 1회차에서 `Bevel(harden_normals=True)` 적용 후 `set_sharp_from_angle(40°)`를 다시 호출해 굳힌 노멀을 덮어쓰면서 평면 탄창 옆면이 비스듬한 베벨과 보간되어 대각선 반사 얼룩이 생겼다.
   - 수정: 베벨 그룹은 `Bevel` 적용 전에만 `use_smooth = True`를 켜고 적용 뒤 `set_sharp_from_angle`을 호출하지 않아 커스텀 굳힌 노멀(평면은 완전 평면, 베벨 띠만 부드러움)을 그대로 보존했고, `join()` 시 커스텀 노멀이 있는 그룹을 활성 오브젝트로 두어 병합 후에도 유지되게 했다. 탄창 단면도 사전 45° 모따기 대신 직각 4면 로프트에 진짜 Bevel을 적용해 H30 등 모든 탄창 옆면의 반사 얼룩을 제거했다.
   - 베벨 폭을 realpilot 가구 수준에 맞춰 `1.4 mm`(fine) / `2.4 mm`(soft) / `3.6 mm`(chunk)로 키웠다(`use_clamp_overlap=True`).
3. **권총 5종 보완**:
   - 얇은 `<` 선처럼 보이던 방아쇠와 철사 같던 방아쇠울을 프레임·손잡이에 단단히 붙는 두께 있는 몰드 방아쇠울(`6.2 mm` 두께)과 두꺼운 곡선 방아쇠로 교체했다.
   - K45·HX45를 포함한 모든 권총에서 슬라이드와 프레임을 수직으로 `3~4 mm` 겹치게 맞춰 틈·어긋남을 제거했다.
   - 평평한 판 손잡이를 앞뒤가 둥글고 손바닥 곡면(palm swell)이 있는 `rounded_grip`으로 바꾸고, 정점 색 체커링/줄무늬와 측면 슬라이드 스톱·탄창 멈치를 추가했다.
4. **돌격소총·기관단총 9종 보완**:
   - 상·하부 리시버 경계, 홈을 판 탄피 배출구+더스트 커버+탄피 튕김판(CR-7·AR-S·S24·T9), 장전 손잡이, 조정간, 나팔형 탄창 삽입구 테두리(magwell collar), 실제 3D 기둥·홈 구조의 총열 덮개 방열구, 총구 소염기(버드케이지/사선 컴펜세이터)를 추가했다.
   - 탄창 규격을 구경에 맞춰 통일: 5.56·7.62 소총(`CR-7`, `KR-5`, `BP-3`, `AR-S`, `KR-62`, `DR`)은 앞으로 휜 보강 리브 곡선 탄창, 9mm·.45 기관단총(`V9`, `T9`, `C45`, `Q9`)은 곧은 막대 탄창(1회차에서 휘어 있던 `T9`를 곧게 수정).
   - CR-7 개머리판에 뺨 받침 경사·길이 조절 레버·고무 패드를 추가했다.
5. **나무 개머리판·총몸 나뭇결 및 손잡이 목 둥글림**:
   - `oct_loft`에 길이 방향(`subdiv`)뿐 아니라 옆면 세로 방향(`v_subdiv=3~4`) 분할을 추가해, 정점 색만으로도 호두나무·어두운 나무·자작나무 개머리판과 총몸에 가로 방향 유기적 나뭇결 줄무늬가 선명하게 나타나게 했다.
   - 개머리판 목 아래쪽 손잡이 곡선과 고무/황동 패드 단차를 다듬었다.
6. **부착물 13종·탄약 6종**:
   - 부착물 13종은 승인된 1회차 모양을 유지하고 단일 표면(`rp_gun_palette` + `COLOR_0`)으로만 통합했다. 탄약 상자 6종은 1회차와 동일한 단일 표면(`rp_gun_ammo_box`)을 유지했다.

## 2회차 삼각형 수 및 크기 표 (전 모델 표면 1개, 총 GLB 용량 3,914,652 바이트 ≈ 3.73 MB)

### 총기 35정 (한도 3,000 / 최소 810 / 최대 2,416 / 합계 58,658 / 표면 전부 1)

| # | ID | 종류 | 탄 | 자리 | 삼각형 | 표면 | 크기 W × H × L (m) |
|---:|---|---|---|---:|---:|---:|---|
| 1 | `gun_p9_compact` | pistol | 9mm | M T U G | 1,038 | 1 | 0.032 × 0.137 × 0.195 |
| 2 | `gun_k17_service` | pistol | 9mm | M T U G | 1,102 | 1 | 0.035 × 0.155 × 0.235 |
| 3 | `gun_k45_military` | pistol | .45 | M T U G | 1,226 | 1 | 0.037 × 0.159 × 0.247 |
| 4 | `gun_ds9_target` | pistol | 9mm | M T U G | 1,222 | 1 | 0.034 × 0.168 × 0.272 |
| 5 | `gun_hx45_heavy` | pistol | .45 | T U G | 1,110 | 1 | 0.039 × 0.178 × 0.277 |
| 6 | `gun_r6_snub` | revolver | .357 | U | 1,170 | 1 | 0.038 × 0.131 × 0.187 |
| 7 | `gun_r6_service` | revolver | .357 | T U | 1,326 | 1 | 0.040 × 0.153 × 0.252 |
| 8 | `gun_r8_longbarrel` | revolver | .357 | M T U | 1,482 | 1 | 0.044 × 0.161 × 0.344 |
| 9 | `gun_rx_hunter` | revolver | .357 | T U | 1,454 | 1 | 0.046 × 0.166 × 0.366 |
| 10 | `gun_v9_compact` | smg | 9mm | M T U G S | 1,836 | 1 | 0.065 × 0.222 × 0.334 |
| 11 | `gun_t9_tactical` | smg | 9mm | M T U G S | 2,232 | 1 | 0.067 × 0.262 × 0.480 |
| 12 | `gun_c45_smg` | smg | .45 | M T U G S | 1,896 | 1 | 0.071 × 0.278 × 0.505 |
| 13 | `gun_q9_machine_pistol` | smg | 9mm | M U G | 1,688 | 1 | 0.036 × 0.248 × 0.296 |
| 14 | `gun_h7_bolt` | hunting_rifle | 7.62 | M T U | 1,946 | 1 | 0.082 × 0.178 × 1.080 |
| 15 | `gun_l9_lever` | hunting_rifle | 7.62 | T U | 1,994 | 1 | 0.041 × 0.172 × 0.970 |
| 16 | `gun_h30_semi` | hunting_rifle | 7.62 | M T U G | 2,122 | 1 | 0.066 × 0.178 × 1.040 |
| 17 | `gun_hm_mountain` | hunting_rifle | 7.62 | M T | 1,234 | 1 | 0.077 × 0.171 × 0.990 |
| 18 | `gun_c10_classic` | hunting_rifle | 7.62 | T U | 2,406 | 1 | 0.083 × 0.182 × 1.140 |
| 19 | `gun_s308_precision` | sniper_rifle | 7.62 | M T U G | 1,810 | 1 | 0.091 × 0.186 × 1.162 |
| 20 | `gun_s24_marksman` | sniper_rifle | 7.62 | M T U G | 2,204 | 1 | 0.066 × 0.229 × 1.092 |
| 21 | `gun_dr_semi_sniper` | sniper_rifle | 7.62 | M T G | 2,416 | 1 | 0.065 × 0.177 × 1.210 |
| 22 | `gun_tl_longshot` | sniper_rifle | 7.62 | M T U | 1,226 | 1 | 0.098 × 0.198 × 1.251 |
| 23 | `gun_cr7_carbine` | assault_rifle | 5.56 | M T U G | 2,340 | 1 | 0.048 × 0.258 × 0.842 |
| 24 | `gun_kr5_rifle` | assault_rifle | 5.56 | M T U G | 2,368 | 1 | 0.066 × 0.241 × 0.923 |
| 25 | `gun_bp3_bullpup` | assault_rifle | 5.56 | M T U G | 1,848 | 1 | 0.070 × 0.289 × 0.759 |
| 26 | `gun_ars_short` | assault_rifle | 5.56 | M T U G S | 1,996 | 1 | 0.067 × 0.245 × 0.508 |
| 27 | `gun_kr62_rifle` | assault_rifle | 7.62 | M T U G | 2,168 | 1 | 0.072 × 0.254 × 0.963 |
| 28 | `gun_sg6_pump` | pump_shotgun | 12ga | M T U | 1,702 | 1 | 0.046 × 0.183 × 1.020 |
| 29 | `gun_sg5_field` | pump_shotgun | 12ga | M T U | 1,694 | 1 | 0.043 × 0.186 × 1.160 |
| 30 | `gun_sgs_short` | pump_shotgun | 12ga | U S | 810 | 1 | 0.046 × 0.158 × 0.570 |
| 31 | `gun_sgt_tactical` | pump_shotgun | 12ga | T U | 1,684 | 1 | 0.060 × 0.169 × 0.950 |
| 32 | `gun_db_side_by_side` | double_shotgun | 12ga | (없음) | 1,492 | 1 | 0.044 × 0.180 × 1.120 |
| 33 | `gun_db_over_under` | double_shotgun | 12ga | T | 1,616 | 1 | 0.043 × 0.186 × 1.140 |
| 34 | `gun_db_sawn_off` | double_shotgun | 12ga | (없음) | 1,192 | 1 | 0.045 × 0.154 × 0.510 |
| 35 | `gun_db_coach` | double_shotgun | 12ga | U | 1,608 | 1 | 0.048 × 0.191 × 0.880 |

### 부착물 13개 (한도 1,200 / 최소 184 / 최대 740 / 합계 4,836 / 표면 전부 1)

| # | ID | 자리 | 삼각형 | 표면 | 크기 W × H × L (m) |
|---:|---|---|---:|---:|---|
| 1 | `att_suppressor_pistol` | M | 306 | 1 | 0.033 × 0.033 × 0.148 |
| 2 | `att_suppressor_rifle` | M | 362 | 1 | 0.043 × 0.043 × 0.198 |
| 3 | `att_long_barrel` | M | 288 | 1 | 0.026 × 0.024 × 0.172 |
| 4 | `att_red_dot` | T | 288 | 1 | 0.035 × 0.047 × 0.054 |
| 5 | `att_scope_2x` | T | 572 | 1 | 0.047 × 0.065 × 0.126 |
| 6 | `att_scope_4x` | T | 672 | 1 | 0.050 × 0.071 × 0.222 |
| 7 | `att_scope_8x` | T | 740 | 1 | 0.062 × 0.082 × 0.316 |
| 8 | `att_vertical_grip` | U | 310 | 1 | 0.036 × 0.106 × 0.044 |
| 9 | `att_laser_sight` | U | 224 | 1 | 0.037 × 0.029 × 0.078 |
| 10 | `att_tactical_light` | U | 326 | 1 | 0.034 × 0.039 × 0.096 |
| 11 | `att_ext_mag_pistol` | G | 184 | 1 | 0.025 × 0.081 × 0.038 |
| 12 | `att_ext_mag_rifle` | G | 284 | 1 | 0.030 × 0.107 × 0.093 |
| 13 | `att_stock` | S | 280 | 1 | 0.041 × 0.128 × 0.248 |

### 탄약 상자 6개 (한도 400 / 모두 206 / 합계 1,236 / 표면 전부 1)
1회차와 동일 (`ammo_9mm`, `ammo_45`, `ammo_357`, `ammo_556`, `ammo_762`, `ammo_12ga` 각 206 삼각형, 표면 1개).

## 2회차 전/후 비교 및 진열 그림

- 기존 12장(`01_pistol.png` ~ `12_assembled_mixed.png`)을 2회차 단일 표면 모델로 모두 다시 찍어 직접 열어 확인했다.
- 전/후 비교 그림 추가: `art/samples/guns/13_before_after.png` (좌: 1회차 다중 표면 / 우: 2회차 단일 표면 + 굳힌 노멀 — 권총 `gun_k45_military`, 돌격소총 `gun_cr7_carbine`, 사냥 소총 `gun_h30_semi`).

## 2회차 기준 확인하지 못한 것

- Godot 4.7.2 에디터/게임 창 안에서의 실제 가져오기·`StyleAModels.mesh_for()` 바닥 묶음 그리기·게임 조명에서의 `metallic=0.25, roughness=0.54` 반사감·캐릭터 손 본 결합 자세(지시서 규칙상 Godot 실행 금지로 미실행).
- 모든 호환 총×부착물 조합 전체의 개별 렌더 확인(대표 6정 21개 부착 조합은 `11_assembled_rifles.png`, `12_assembled_mixed.png`로 확인했고, 나머지는 소켓 마커와 좌표 검증으로 확인).
- 사용자의 최종 미술 승인(자동 검사 통과는 미술 승인이 아니다).


---

# 3회차 — 실사판(realpilot) 총·부착물·탄약 (2026-12-12)

2026-12-12 · 브랜치 `f17-gun-art` · 지시서 `ticket_f17_gun_art_round3.md` · 작업자: Antigravity

## 사용자가 정한 것

> "좀 더 실사 총 처럼 가능할까 트리포 사용해서"

- Tripo는 총기 생성을 내용 심사로 거절해 쓰지 않고, 프로젝트에 이미 있는 실사판 환경 파이프라인(`realpilot_env_common.py` + `layers.json` 기존 불투명 텍스처 배열 층)으로 54개 전부를 만들었다.
- 그림체 A GLB(`assets/models/style_a/items/*.glb`), `layers.json`, `textures/`, `realpilot_guns*.py`, 게임 코드(`.gd`/`.tres`)는 건드리지 않았다.
- 자동 검사·스크립트 검증 통과는 미술 승인이 아니다. 최종 그림·사실감 승인은 사용자가 `rp_*.png`를 보고 정한다.

## 만든 방법과 층·정점 색 근거 수치

- 스크립트: `tools/blender/realpilot_guns_rp.py`
- 실행 명령(저장소 루트):
  ```
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_guns_rp.py
  ```
- 출력: `assets/models/realpilot/env/items/<ID>.glb` 54개(합계 10,877,684 바이트 ≈ 10.37 MB). 모든 파일은 `common.export(obj, "items/<ID>", max_triangles, check=True)`로 내보냈으며 단일 표면 `rp_opaque`, `COLOR_0` 알파에 `layers.json` 불투명 층 번호(`idx / 255`), 그림체 A 조각과의 크기 검사(±30 mm)를 전부 통과했다(최대 오차 `10.0 mm`, 대다수 `0.0~3.2 mm`).
- **기존 `layers.json` 층 실측 기준 및 정점 색(선형 RGB) 선정 근거** (`realpilot_env.gdshaderinc` 계산식: `ALBEDO = tex_lin * layer_tint * COLOR.rgb`):

| 층 키(`layers.json`) | 번호 | Rough | Metal | metres | rotate | 실측 `tex_lin * tint` | 의미 재질별 정점 색 `COLOR.rgb` (선형) | 최종 평균 선형 알베도 |
|---|---:|---:|---:|---:|---|---|---|---|
| `steel` | 47 | 0.32 | 0.60 | 0.8 | `false` | `(0.316, 0.325, 0.350)` | `steel_black` `(0.145, 0.150, 0.165)` / `steel_blued` `(0.215, 0.235, 0.275)` / `steel_park` `(0.270, 0.285, 0.290)` / `steel_worn` `(0.450, 0.460, 0.490)` / `steel_bright` `(0.860, 0.880, 0.910)` / `brass` `(1.000, 0.720, 0.240)` | 흑색 `(0.046)` · 블루잉 `(0.070~0.096)` · 파커라이징 `(0.085~0.102)` · 마모 `(0.14~0.17)` · 스테인리스 `(0.27~0.32)` · 황동 `(0.32, 0.23, 0.08)` |
| `rust_metal` | 25 | 0.60 | 0.40 | 1.0 | `false` | `(0.292, 0.249, 0.219)` | `steel_aged` `(0.185, 0.175, 0.170)` (소드오프 쌍열·구식 총열 띠 등 낡은 부분만 제한 사용) | `(0.054, 0.044, 0.037)` |
| `plastic` | 27 | 0.55 | 0.00 | 2.0 | `plain` | `(1.000, 1.000, 1.000)` | `polymer_black` `(0.048, 0.050, 0.055)` / `polymer_fde` `(0.290, 0.210, 0.125)` / `polymer_od` `(0.095, 0.132, 0.075)` / `polymer_grey` `(0.148, 0.158, 0.172)` / `shell_red` `(0.420, 0.042, 0.032)` / `optic_red` `(0.900, 0.045, 0.025)` / `sight_white` `(0.840, 0.870, 0.840)` | `COLOR.rgb` 그대로 적용 |
| `rubber` | 50 | 0.92 | 0.00 | 1.0 | `plain` | `(0.070, 0.070, 0.075)` | `rubber` `(0.720, 0.720, 0.750)` / `grip_rubber` `(0.760, 0.760, 0.790)` / `bore_dark` `(0.130, 0.130, 0.145)` | 고무 `(0.050~0.059)` · 총구/약실/환기구 내부 무광 흑색 `(0.009~0.011)` |
| `wood_furniture` | 32 | 0.60 | 0.00 | 1.5 | `false` | `(0.262, 0.162, 0.098)` | `wood_walnut` `(0.500, 0.365, 0.265)` / `wood_dark` `(0.260, 0.185, 0.135)` / `wood_light` `(0.760, 0.610, 0.390)` (총 길이 방향 결) | 호두나무 `(0.131, 0.059, 0.026)` · 짙은 나무 `(0.068, 0.030, 0.013)` · 밝은 자작 `(0.199, 0.099, 0.038)` |
| `wood_furniture_r` | 51 | 0.60 | 0.00 | 1.5 | `true` | `(0.262, 0.162, 0.098)` | `grip_wood` `(0.520, 0.355, 0.240)` (90도 회전, 권총·리볼버 세로 손잡이 결 + 체커링 음영) | `(0.136, 0.058, 0.024)` |
| `leather` | 45 | 0.55 | 0.00 | 1.0 | `false` | `(0.245, 0.077, 0.018)` | `leather_wrap` `(0.720, 0.680, 0.640)` (소드오프 가죽 손잡이 감싸기, DR 뺨 받침) | `(0.176, 0.052, 0.012)` |
| `enamel` | 46 | 0.30 | 0.10 | 1.0 | `plain` | `(1.000, 1.000, 1.000)` | `optic_lens` `(0.022, 0.078, 0.130)` / `optic_lens_rim` `(0.065, 0.175, 0.260)` / `light_lens` `(0.700, 0.750, 0.800)` (`glass` 층의 건물 방/커튼 셰이더 대신 매끈한 코팅 렌즈 반사) | 어두운 청록 코팅 렌즈 / 반사경 유리 |
| `cardboard` | 48 | 0.95 | 0.00 | 0.6 | `false` | `(0.335, 0.184, 0.073)` | `ammo_kraft` `(0.920, 0.900, 0.860)` (탄약 상자 크라프트 바닥·접힘 홈·손톱 홈) | 자연 골판지 색 |
| `enamel_aged` | 52 | 0.45 | 0.05 | 1.6 | `false` | `(0.936, 0.907, 0.820)` | `ammo_label` 구경별 색 띠(글자·상표 없음) | 낡은 인쇄 색 띠 |

- **모서리 닳음·AO**: 강철 경사 베벨 모서리는 정점 색 `1.34×` 밝힘(황동 제외), 미세 잡음(`grime=0.14`)과 아랫면 음영(`0.80×`) 적용 뒤 Cycles CPU AO(`48` 샘플, `seed=42`, `AO_FLOOR=0.36`, 강도 `0.66`/`0.62`/`0.56`)를 곱했다.

## 실사 형상 개선 내용

- **모든 굳은 모서리 베벨**: `hard`(0.6 mm 1단), `fine`(1.2 mm 1단), `soft`(2.0 mm 1단), `chunk`(3.2 mm 2단) 전 그룹에 `Bevel(harden_normals=True, use_clamp_overlap=True)` 적용. 직육면체 상자 실루엣을 팔각·모따기 단면과 곡면 로프트로 교체.
- **권총 5종**: 상단 모따기 슬라이드, 경사진 뒤쪽(일부 앞쪽) 세레이션 홈, 실제로 오목하게 판 탄피 배출구와 내부 노출 약실 블록·갈퀴, 흰 점/광섬유 점 가늠자·가늠쇠, 12각 슈퍼엘립스 둥근 손잡이+측면 미끄럼 방지 패널/나사, 휜 방아쇠울과 두께 있는 휜 방아쇠, 탄창 바닥판, 총구 왕관 면과 깊은 총열 구멍(`bore_dark`)·복좌 스프링 막대.
- **리볼버 4종**: 36~48각 홈 파인 실린더에 앞면 오목 약실 구멍과 뒷면 황동 탄피 테두리(뇌관 포함) 구현, 곡선 공이치기·측면 실린더 해제 레버·이젝터 로드, 둥근 손잡이+황동 메달리온, 곡선 방아쇠울.
- **기관단총·사냥총·저격총·돌격소총 18종**: 팔각 3D 환기 구멍 총열 덮개(내부 총열·가스관 보임), 노리쇠·장전 손잡이, 5~6단 휜 보강 리브 탄창(9mm/.45는 곧은 리브 탄창), 버드케이지 소염기/사선 보정기/이중 머즐 브레이크, 곡선 방아쇠울, 둥근 개머리판 목.
- **산탄총 8종**: 펌프 4종은 16각 3D 홈 파인 펌프 손잡이와 양쪽 액션 바(SG-T는 천공 방열판·측면 12ga 탄피 4발), 쌍열 4종은 두 총열과 뚜렷한 꺾임 경첩 축·약실 틈새·상단 개폐 레버·쌍방아쇠(코치·소드오프는 외장 곡선 해머).
- **부착물 13종·탄약 6종**: 조준경 2x/4x/8x는 선셰이드 안쪽 깊게 오목한 어두운 코팅 유리 렌즈(`enamel`), 소음기·긴 총열·전술 조명·레이저·확장 탄창·접이식 개머리판 모두 스타일 A 소켓 면에 정확히 밀착. 탄약 상자 6종은 크라프트 골판지+낡은 색 띠+뚜껑 접힘 홈.

## 3회차 1차 렌더 검수 및 수정 사항

- 13장(`rp_01_pistol.png` ~ `rp_13_style_a_vs_rp.png`)을 흐린 날 조명+실제 `textures/` 상자 투영으로 렌더해 전부 직접 열어 확인했고, 1차에서 잡은 결함 4건을 모두 수정한 뒤 전 54개 GLB와 13장 그림을 다시 생성·재확인했다:
  1. 권총 `sculpted_slide` 로프트 정점 감기 방향 반전으로 인한 노멀 뒤집힘 수정 → 정상 기계 가공 강철 음영 복원.
  2. 클래식 개머리판 하단 멜빵 고리 핀이 경사 아래로 1 cm 떠 있던 문제 → 개머리판 하단선 보간 위치에 안쪽 8 mm 깊이로 고정.
  3. 호두나무·어두운 나무 색이 밝고 옅어 보이던 점과 H7/상하쌍열 뺨받침 네모 패치 제거 → 진하고 따뜻한 호두나무/자작나무 보정 및 유기적 결 보강.
  4. `rust_metal`(벗겨진 회색 페인트 얼룩)을 깨끗한 리시버(L9·C45·KR-5·코치)에서 빼고 소드오프·C10 총열 띠 등 낡은 부위에만 제한 사용.

## 3회차 삼각형 수 및 크기 검사 요약 (전 54개 표면 `rp_opaque` 1개, 크기 검사 전부 통과)

- **총기 35정** (한도 6,000 / 최소 2,216 / 최대 5,096 / 합계 126,614):
  - 권총 5정: 2,878 ~ **3,514** (`gun_ds9_target`)
  - 리볼버 4정: 2,546 ~ **3,494** (`gun_r8_longbarrel`)
  - 기관단총 4정: 3,272 ~ **4,708** (`gun_t9_tactical`)
  - 사냥총 5정: 2,462 ~ **3,866** (`gun_c10_classic`)
  - 저격총 4정: 2,722 ~ **5,052** (`gun_s24_marksman`)
  - 돌격소총 5정: 4,284 ~ **5,096** (`gun_cr7_carbine`)
  - 펌프 산탄총 4정: 2,810 ~ **4,916** (`gun_sgt_tactical`)
  - 쌍열 산탄총 4정: 2,216 ~ **2,944** (`gun_db_over_under`)
- **부착물 13개** (한도 2,000 / 최소 396 / 최대 **1,410** `att_scope_8x` / 합계 8,562)
- **탄약 상자 6개** (한도 600 / 전부 **398** / 합계 2,388)
- **크기 검사(`common.export(..., check=True)`)**: 54개 전부 그림체 A 대비 허용 오차(±30 mm) 이내 통과, 전체 최대 오차 `10.0 mm`(`gun_cr7_carbine`, 나머지 53개는 `0.0~4.8 mm`).

## 3회차 확인 그림 (`art/samples/guns/rp_*.png`, 총 13장)

- 종류별 8장: `rp_01_pistol.png`, `rp_02_revolver.png`, `rp_03_smg.png`, `rp_04_hunting_rifle.png`, `rp_05_sniper_rifle.png`, `rp_06_assault_rifle.png`, `rp_07_pump_shotgun.png`, `rp_08_double_shotgun.png`
- 부착물·탄약 2장: `rp_09_attachments.png`, `rp_10_ammo.png`
- 부착물 장착 확인 1장: `rp_11_assembled.png` (그림체 A GLB의 `socket_*` 위치에 실사판 총+실사판 부착물 직접 결합)
- 가까이 3/4 확인 1장: `rp_12_closeup.png` (K45 권총, R8 리볼버, CR-7+4x 조준경, 코치 쌍열 산탄총)
- 그림체 A vs 실사판 나란히 비교 1장: `rp_13_style_a_vs_rp.png` (K45, R8, CR-7, SG-6)

## 3회차 기준 확인하지 못한 것

- Godot 4.7.2 에디터/게임 안에서 `RealPilotEnv.mesh_for("items/<id>")` 실제 로드, `realpilot_env.gdshader` 근거리 디테일(`DETAIL_SCALE=4.7`)·게임 흐린 날 조명 반사감, 캐릭터 손 본 부착 자세(지시서 금지 규칙상 Godot 미실행).
- 모든 호환 총×부착물 전수 조합 개별 렌더(대표 4정 17개 부착 조합은 `rp_11_assembled.png`로 육안 확인, 나머지는 그림체 A 소켓 좌표 일치 및 ±10 mm 크기 검사로 확인).
- 사용자의 최종 미술 승인.


---

# 4회차 — 실사판 총 모양·비율 재설계, 내장 소켓, 재질 대비 개선 (2026-12-12)

2026-12-12 · 브랜치 `f17-gun-art` · 지시서 `ticket_f17_gun_art_round4.md` · 작업자: Antigravity

## 사용자가 정한 것

> 3회차 결과를 보고 "A" — 그림체 A와 같은 크기 규칙을 풀고 실제 총 비율로 모양을 새로 잡는다.

- 총 35정은 그림체 A 크기 맞춤(`check=True`)을 풀고 실제 총기 비율(§2 길이 범위)로 새로 모델링했으며, 부착물 13개·탄약 상자 6개는 기존과 같이 `common.export(..., check=True)`로 그림체 A 크기 검사를 유지했다.
- 그림체 A GLB(`assets/models/style_a/items/*.glb`), `realpilot_env_common.py`, `layers.json`, `textures/`, 게임 코드(`.gd`/`.tres`)는 건드리지 않았다.
- 자동 검사·스크립트 검증 통과는 미술 승인이 아니다. 최종 실루엣·재질감 승인은 사용자가 `rp_*.png` 14장을 보고 정한다.

## 4회차 핵심 변경

1. **실사판 총 GLB에 소켓 빈 오브젝트 직접 내장 (`export_rp_gun`)**:
   - `common.collapse_surfaces(obj)`로 `rp_opaque` 단일 표면과 `COLOR_0.a` 층 번호를 구운 뒤, 각 총의 계약 자리(`M/T/U/G/S`)에 해당하는 `socket_muzzle`, `socket_top`, `socket_under`, `socket_magazine`, `socket_stock` Empty를 메시 오브젝트의 자식(`emp.parent = obj`, 회전 없음)으로 붙여 `common.export()`와 동일한 glTF 내보내기 옵션으로 함께 내보냈다.
   - 자동 검증에 **내보낸 GLB 재불러오기(`bpy.ops.import_scene.gltf`) 검사**를 추가해 54개 전부 메시 1개(`MeshInstance`), 표면 1개(`rp_opaque`), 총 35정의 자식 소켓 이름 집합이 1회차 슬롯 표와 정확히 일치하고 §2 길이 범위 안에 드는지 검증했다.
2. **모양 전면 재설계 (§3)**:
   - **권총 5정**: 슬라이드 상단 긴 피카티니 레일 제거, 위 자리(`T`)는 슬라이드 뒤쪽 오목한 광학 받침판(모듈 플레이트 + 고정 나사)으로 변경. 방아쇠울을 손가락 하나 크기(안쪽 폭 약 `2.4~2.6 cm`)로 축소, 손잡이 뒤 기울기 약 `18°` + 곡면 손등받이(비버테일) 추가, 슬라이드:프레임 높이 비 약 `1:1`, 아래 자리(`U`)는 프레임 앞쪽 짧은 레일만 유지.
   - **리볼버 4정**: 긴 상단 레일 제거(위 자리가 있는 3정은 총열 윗리브 위에 짧은 저상형 받침판만 배치). 실린더 위 가느다란 윗띠(톱 스트랩), 총열 아래 둥근 이젝터 막대 덮개(언더러그 슈라우드 + 이젝터 로드), 둥글게 깎은 곡선 나무 손잡이(`revolver_grip`, 황동 메달리온)로 전면 교체.
   - **개머리판 전면 재조형**: 넓적한 삼각 판을 전부 폐기하고 `egg_loft` 타원 단면 기반의 뺨 받침(콤)·가늘어지는 손목(그립 목)·두꺼운 고무 패드(또는 황동 패드)로 재설계. CR-7은 완충관(버퍼 튜브)+개방형 조절창 카빈 개머리판, S24·KR-62·SG-T·TL은 가느다란 목+뺨 받침+어깨 고무 패드 전술 개머리판, DR은 둥근 엄지구멍 목재 개머리판으로 교체.
   - **탄창 규격 정교화**: 5.56 소총(`CR-7`, `KR-5`, `BP-3`, `AR-S`)은 완만하게 휜 30발 탄창(폭 `2.3 cm`, 세로 약 `18 cm`), 7.62(`KR-62`)는 더 크게 휜 바나나형 30발 탄창, 9mm·.45 기관단총(`V9`, `T9`, `C45`, `Q9`)은 곧은 막대 탄창(V9·Q9는 손잡이 각도 `-17~-17.5°`에 직선 정렬). 불펍(`BP-3`)은 손잡이 뒤에 탄창 배치.
   - **기관단총·돌격소총 디테일**: 장전 손잡이, 힌지형 탄피 배출구 덮개(더스트 커버), 총열 덮개 앞쪽 플립업/후드 가늠쇠, 약 `18°` 기울기+손가락 홈 권총 손잡이 적용. 상표·각인·글자 없음.
3. **재질 대비 개선 (§4)**:
   - 검은 폴리머(`polymer_black`, `grip_polymer`)를 무광 `rubber` 층(roughness `0.92`)의 어두운 톤으로 옮겨 흐린 날 하늘 반사로 회색으로 뜨던 현상을 제거하고, 고무(`rubber`, `grip_rubber`)는 더 어두운 무광으로 분리했다.
   - 블루잉 강철(`steel_blued`)은 선형 정점 색 `(0.220, 0.242, 0.290)`을 기준으로, 베벨 경사 모서리 닳음을 `(0.48, 0.50, 0.55)`까지 밝게 강조해 금속 모서리가 선명하게 읽히게 했다. 슬라이드 vs 프레임, 상부 vs 하부 리시버, 총열 vs 총열 덮개의 밝기를 부품마다 다르게 배치했다.
   - 사막색(`polymer_fde` `(0.145, 0.122, 0.092)`)·올리브(`polymer_od` `(0.056, 0.068, 0.048)`)는 채도와 밝기를 낮춘 실제 전술 총기 톤으로 조정했고, 나무(`wood_walnut` `(0.315, 0.148, 0.092)`, `wood_dark` `(0.205, 0.092, 0.060)`, `grip_wood` `(0.305, 0.140, 0.085)`)는 더 어둡고 붉은 호두나무 색으로 보정했다.

## 4회차 총 35정 길이(cm)·소켓·삼각형 표 (전부 `rp_opaque` 1표면, 재불러오기 검증 통과)

| # | ID | 종류 | 길이 (cm) | 허용 범위 (cm) | 삼각형 | 내장 소켓 목록 |
|---:|---|---|---:|---|---:|---|
| 1 | `gun_p9_compact` | pistol | 18.0 | 17~24 | 2,986 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 2 | `gun_k17_service` | pistol | 21.2 | 17~24 | 3,386 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 3 | `gun_k45_military` | pistol | 22.7 | 17~24 | 3,310 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 4 | `gun_ds9_target` | pistol | 23.3 | 17~24 | 3,490 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 5 | `gun_hx45_heavy` | pistol | 24.7 | 17~26 | 3,266 | `socket_magazine`, `socket_top`, `socket_under` |
| 6 | `gun_r6_snub` | revolver | 18.1 | 15~19 | 2,714 | `socket_under` |
| 7 | `gun_r6_service` | revolver | 24.2 | 23~34 | 3,010 | `socket_top`, `socket_under` |
| 8 | `gun_r8_longbarrel` | revolver | 31.3 | 23~34 | 3,382 | `socket_muzzle`, `socket_top`, `socket_under` |
| 9 | `gun_rx_hunter` | revolver | 33.2 | 23~34 | 3,274 | `socket_top`, `socket_under` |
| 10 | `gun_v9_compact` | smg | 38.1 | 35~65 | 4,452 | `socket_magazine`, `socket_muzzle`, `socket_stock`, `socket_top`, `socket_under` |
| 11 | `gun_t9_tactical` | smg | 48.5 | 35~65 | 4,852 | `socket_magazine`, `socket_muzzle`, `socket_stock`, `socket_top`, `socket_under` |
| 12 | `gun_c45_smg` | smg | 52.0 | 35~65 | 3,816 | `socket_magazine`, `socket_muzzle`, `socket_stock`, `socket_top`, `socket_under` |
| 13 | `gun_q9_machine_pistol` | smg | 34.5 | 28~38 | 3,720 | `socket_magazine`, `socket_muzzle`, `socket_under` |
| 14 | `gun_h7_bolt` | hunting_rifle | 108.5 | 100~118 | 2,346 | `socket_muzzle`, `socket_top`, `socket_under` |
| 15 | `gun_l9_lever` | hunting_rifle | 103.0 | 100~118 | 2,418 | `socket_top`, `socket_under` |
| 16 | `gun_h30_semi` | hunting_rifle | 106.0 | 100~118 | 3,162 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 17 | `gun_hm_mountain` | hunting_rifle | 102.5 | 100~118 | 1,902 | `socket_muzzle`, `socket_top` |
| 18 | `gun_c10_classic` | hunting_rifle | 114.0 | 100~118 | 2,954 | `socket_top`, `socket_under` |
| 19 | `gun_s308_precision` | sniper_rifle | 116.4 | 105~125 | 4,242 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 20 | `gun_s24_marksman` | sniper_rifle | 110.4 | 105~125 | 5,280 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 21 | `gun_dr_semi_sniper` | sniper_rifle | 120.5 | 105~125 | 3,840 | `socket_magazine`, `socket_muzzle`, `socket_top` |
| 22 | `gun_tl_longshot` | sniper_rifle | 123.0 | 105~125 | 2,470 | `socket_muzzle`, `socket_top`, `socket_under` |
| 23 | `gun_cr7_carbine` | assault_rifle | 88.5 | 85~100 | 5,720 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 24 | `gun_kr5_rifle` | assault_rifle | 92.4 | 85~100 | 4,360 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 25 | `gun_bp3_bullpup` | assault_rifle | 74.3 | 68~78 | 4,996 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 26 | `gun_ars_short` | assault_rifle | 56.2 | 50~65 | 4,992 | `socket_magazine`, `socket_muzzle`, `socket_stock`, `socket_top`, `socket_under` |
| 27 | `gun_kr62_rifle` | assault_rifle | 95.5 | 85~100 | 5,192 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 28 | `gun_sg6_pump` | pump_shotgun | 101.5 | 95~108 | 3,670 | `socket_muzzle`, `socket_top`, `socket_under` |
| 29 | `gun_sg5_field` | pump_shotgun | 106.5 | 95~108 | 3,726 | `socket_muzzle`, `socket_top`, `socket_under` |
| 30 | `gun_sgs_short` | pump_shotgun | 65.8 | 60~72 | 2,890 | `socket_stock`, `socket_under` |
| 31 | `gun_sgt_tactical` | pump_shotgun | 98.5 | 95~108 | 4,912 | `socket_top`, `socket_under` |
| 32 | `gun_db_side_by_side` | double_shotgun | 109.5 | 100~112 | 1,876 | (없음) |
| 33 | `gun_db_over_under` | double_shotgun | 110.5 | 100~112 | 2,432 | `socket_top` |
| 34 | `gun_db_sawn_off` | double_shotgun | 49.5 | 42~55 | 1,516 | (없음) |
| 35 | `gun_db_coach` | double_shotgun | 102.0 | 100~112 | 2,208 | `socket_under` |

- **부착물 13개** (한도 2,000 / 최대 `1,410` `att_scope_8x` / `common.export(..., check=True)` 그림체 A 크기 검사 최대 오차 `2.0 mm`)
- **탄약 상자 6개** (한도 600 / 전부 `398` / 그림체 A 크기 검사 최대 오차 `0.3 mm`)

## 4회차 확인 그림 (`art/samples/guns/rp_*.png`, 총 14장)

- 종류별 8장: `rp_01_pistol.png` ~ `rp_08_double_shotgun.png`
- 부착물·탄약 2장: `rp_09_attachments.png`, `rp_10_ammo.png`
- 부착물 장착 확인 1장: `rp_11_assembled.png` (실사판 총 GLB에 직접 내장된 `socket_*` 빈 오브젝트 위치에 실사판 부착물 결합)
- 가까이 3/4 확인 1장: `rp_12_closeup.png` (K45, R8, CR-7+4배 조준경, 코치 쌍열)
- 3회차 실사판 vs 4회차 실사판 비교 1장: `rp_13_style_a_vs_rp.png` (K45, R8, CR-7, SG-6)
- 게임 3인칭 거리 확인 1장: `rp_14_game_distance.png` (1.75 m 사람 키 막대 옆에 총 8종을 1:1 실제 크기로 세우고 4.0 m 원근 카메라로 촬영)

## 4회차 기준 확인하지 못한 것

- Godot 4.7.2 에디터/게임 안에서 실사판 총 GLB의 내장 자식 `socket_*` 노드 읽기·부착물 런타임 결합·실제 게임 흐린 날 조명과 `DETAIL_SCALE=4.7` 근거리 셰이더 반사감·캐릭터 손 본 결합 자세(지시서 금지 규칙상 Godot 미실행).
- 모든 호환 총×부착물 조합 전체의 개별 렌더(대표 4정 17개 부착물 조합은 `rp_11_assembled.png`로 육안 확인, 나머지 31정은 GLB 내장 소켓 좌표·회전·이름 집합 자동 검증으로 확인).
- 사용자의 최종 미술 승인.


---

# 5회차 — CC0 사진 텍스처 총 모델 바탕 35정 + 부착물 13개 (2026-12-12)

2026-12-12 · 브랜치 `f17-gun-art` · 지시서 `ticket_f17_gun_art_round5.md` · 작업자: Antigravity

## 사용자가 정한 것

> "이 모델들 다 다운받아서 활용해줘 조금 더 디테일 하게 다듬어주고"
> 사용자 선택: "8정 바탕 변형", "모델별 텍스처 1K"

- 4회차 실사판(`assets/models/realpilot/env/items/`)은 지우지 않고 대체 경로로 유지했으며, 새 폴더 `assets/models/realpilot/cc0/items/`에 총 35정 + 부착물 13개, 모두 **48개 GLB**를 생성했다(탄약 상자 6개는 4회차 것을 그대로 사용).
- 원본 팩(`3dmodelscc0` "Free CC0 Guns & Explosives Pack", CC0 1.0)은 로컬 읽기 전용 경로에서만 참조하며 저장소에 원본 FBX·압축·2K PNG를 넣지 않았다. 출처·변경 내역은 `assets/models/realpilot/cc0/LICENSES.md`에 기록했다.
- 자동 검사·스크립트 검증 통과는 미술 승인이 아니다. 최종 그림·실루엣·질감 승인은 사용자가 `art/samples/guns/cc0_*.png` 13장을 보고 정한다.

## 만든 방법

- 스크립트: `tools/blender/cc0_guns.py` (Blender 5.3 백그라운드, 원본 폴더 경로를 `-- <원본 폴더>` 인자로 전달)
- 실행 명령(저장소 루트):
  ```
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python-exit-code 1 --python tools/blender/cc0_guns.py -- "<downloads>/3dmodelscc0/free-cc0-guns-explosives-pack/x"
  ```
- **노멀 방향·각인 제거·1K JPEG 규격**:
  - 8개 원본 팩의 노멀 맵을 Height 맵 수직 기울기(`dH/dv`)와 상관계수+육안으로 검수한 결과, 6종(`AK-47`, `M4A1`, `Sniper`, `Shotgun`, `Luger`, `GreaseGun`)이 DirectX 방향, 2종(`Makarov`, `Suomi_KP`)이 이미 OpenGL 방향임을 확인해 DirectX 6종만 초록 채널을 뒤집어 전체 48개 모델을 OpenGL 노멀로 통일했다.
  - 실존 총기 각인·문자·문양 3곳(`AK-47` 키릴 조정간 문자 `ЕА`/`АВ`, `M4A1` `SAFE` 각인, `Makarov` 손잡이 양면 별 메달리온)을 2K 단계에서 주변 표면·체커링으로 덮어 제거한 뒤 2×2 박스 필터로 1024×1024 축소했다.
  - 모든 48개 GLB는 **메시 1개 · 재질 1개 · 내장 1024×1024 JPEG 텍스처 3장(`baseColor`, OpenGL `normal`, `ORM[R=AO, G=Roughness, B=Metallic]`, `occlusionTexture`·`metallicRoughnessTexture` 공유) · 정점 색(`COLOR_0`) 없음** 규격을 지키며, 총 35정은 자식 `socket_*` 빈 오브젝트를 직접 내장했다.
- **변형 및 텍스처 조각 방식**:
  - CC0 바탕 26정 + 조준경 3종: 원본 파츠 재배치(예: `Sniper` 기울기 `-10.641°` 수평 보정 및 기본 조준경 분리→`att_scope_2x/4x/8x`, `Luger` `180°` 반전·분리 탄창 삽입, `Makarov` 분리 탄창 삽입/연장, `GreaseGun`·`M4A1`·`Suomi_KP`·`Shotgun` 개머리판 제거로 `S` 슬롯 5종 구현, `M4A1` 불펍 재배치 `gun_bp3_bullpup`), 총열/개머리 길이 변형, 재질 마스크 기반 마감 변형(블루잉·파커라이징·스테인리스·흑색/FDE/OD 폴리머·`Shotgun` 나무결을 `Sniper` 개머리판에 이식), 그리고 원본 아틀라스의 깨끗한 금속/나무/폴리머 UV 조각을 입힌 레일·광학 받침판·소염기·손잡이·방열판·어댑터 추가.
  - 팩에 없는 9정(리볼버 4, 쌍열 산탄총 4, 레버액션 `gun_l9_lever`)과 조준경 외 부착물 10개: 4회차 도형(`realpilot_guns_rp.py`)에 이 CC0 팩의 실제 사진 텍스처 조각(금속·나무·폴리머·고무·가죽·광학 렌즈)을 입힌 뒤 비겹침 `Smart UV Project`로 새 1K 아틀라스(BaseColor, OpenGL Normal, ORM + Cycles CPU 24샘플 AO)를 구웠다.
- **1차 렌더 육안 검수 및 수정**:
  - 13장(`cc0_01_pistol.png` ~ `cc0_13_game_distance.png`)을 모두 열어 검수하고, 1차에서 잡은 결함(T9·BP-3·SG-S 추가 손잡이의 계단형 단차→단일 곡면 로프트 손잡이로 교체, BP-3 불펍 리시버-덮개 틈과 기존 손잡이 잔여부 제거, AR-S 뒤끝 개머리 어댑터 틈 제거, P9·DS9·T9 하단 레일 밀착 보정, S24 네모 개머리판→경사형 정밀 개머리판+투톤 FDE/강철 대비, DR 곡선 탄창 바닥 소켓 좌표 보정, RX Hunter·Sawn-Off DB 타일 색감 보정, `cc0_10_assembled.png` 행 간격 확대)을 모두 수정해 48개 GLB와 13장 그림을 재생성·재확인했다.

## 5회차 총 35정 표 (전부 메시 1 · 재질 1 · 1024 JPEG 3장 · 정점 색 없음 · 최대 9,636 삼각형 ≤ 12,000)

| # | ID | 바탕 | 길이 (cm) | 삼각형 | 소켓 |
|---:|---|---|---:|---:|---|
| 1 | `gun_p9_compact` | Makarov | 18.2 | 4,299 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 2 | `gun_k17_service` | Makarov | 21.2 | 4,343 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 3 | `gun_k45_military` | Makarov | 22.8 | 4,343 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 4 | `gun_ds9_target` | Luger | 23.4 | 5,366 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 5 | `gun_hx45_heavy` | Luger | 25.0 | 5,894 | `socket_magazine`, `socket_top`, `socket_under` |
| 6 | `gun_r6_snub` | 4회차+CC0재질 | 18.1 | 2,714 | `socket_under` |
| 7 | `gun_r6_service` | 4회차+CC0재질 | 24.2 | 3,010 | `socket_top`, `socket_under` |
| 8 | `gun_r8_longbarrel` | 4회차+CC0재질 | 31.3 | 3,382 | `socket_muzzle`, `socket_top`, `socket_under` |
| 9 | `gun_rx_hunter` | 4회차+CC0재질 | 33.2 | 3,274 | `socket_top`, `socket_under` |
| 10 | `gun_v9_compact` | Grease_Gun | 39.5 | 6,181 | `socket_magazine`, `socket_muzzle`, `socket_stock`, `socket_top`, `socket_under` |
| 11 | `gun_t9_tactical` | Suomi_KP | 49.5 | 8,619 | `socket_magazine`, `socket_muzzle`, `socket_stock`, `socket_top`, `socket_under` |
| 12 | `gun_c45_smg` | Grease_Gun | 54.0 | 6,821 | `socket_magazine`, `socket_muzzle`, `socket_stock`, `socket_top`, `socket_under` |
| 13 | `gun_q9_machine_pistol` | Makarov | 33.5 | 4,615 | `socket_magazine`, `socket_muzzle`, `socket_under` |
| 14 | `gun_h7_bolt` | Sniper+Shotgun나무 | 108.5 | 4,548 | `socket_muzzle`, `socket_top`, `socket_under` |
| 15 | `gun_l9_lever` | 4회차+CC0재질 | 103.0 | 2,418 | `socket_top`, `socket_under` |
| 16 | `gun_h30_semi` | Sniper+Shotgun나무 | 105.5 | 4,916 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 17 | `gun_hm_mountain` | Sniper | 102.0 | 4,006 | `socket_muzzle`, `socket_top` |
| 18 | `gun_c10_classic` | Sniper+Shotgun나무 | 114.0 | 4,680 | `socket_top`, `socket_under` |
| 19 | `gun_s308_precision` | Sniper | 116.5 | 5,578 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 20 | `gun_s24_marksman` | M4A1 | 110.5 | 7,824 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 21 | `gun_dr_semi_sniper` | AK-47 | 120.5 | 5,953 | `socket_magazine`, `socket_muzzle`, `socket_top` |
| 22 | `gun_tl_longshot` | Sniper | 123.0 | 5,290 | `socket_muzzle`, `socket_top`, `socket_under` |
| 23 | `gun_cr7_carbine` | M4A1 | 88.5 | 8,066 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 24 | `gun_kr5_rifle` | AK-47 | 92.5 | 6,305 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 25 | `gun_bp3_bullpup` | M4A1(불펍) | 73.5 | 9,636 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 26 | `gun_ars_short` | M4A1 | 56.5 | 7,464 | `socket_magazine`, `socket_muzzle`, `socket_stock`, `socket_top`, `socket_under` |
| 27 | `gun_kr62_rifle` | AK-47 | 95.5 | 6,033 | `socket_magazine`, `socket_muzzle`, `socket_top`, `socket_under` |
| 28 | `gun_sg6_pump` | Shotgun | 101.5 | 2,972 | `socket_muzzle`, `socket_top`, `socket_under` |
| 29 | `gun_sg5_field` | Shotgun | 106.5 | 3,016 | `socket_muzzle`, `socket_top`, `socket_under` |
| 30 | `gun_sgs_short` | Shotgun | 65.5 | 2,176 | `socket_stock`, `socket_under` |
| 31 | `gun_sgt_tactical` | Shotgun | 98.5 | 3,432 | `socket_top`, `socket_under` |
| 32 | `gun_db_side_by_side` | 4회차+CC0재질 | 109.5 | 1,876 | (없음) |
| 33 | `gun_db_over_under` | 4회차+CC0재질 | 110.5 | 2,432 | `socket_top` |
| 34 | `gun_db_sawn_off` | 4회차+CC0재질 | 49.5 | 1,516 | (없음) |
| 35 | `gun_db_coach` | 4회차+CC0재질 | 102.0 | 2,208 | `socket_under` |

- **부착물 13개** (`att_scope_2x/4x/8x`: `Sniper` 조준경 바탕 각 1,160 삼각형 / 나머지 10개: 4회차+CC0재질 396~648 삼각형 / 그림체 A 대비 크기 차이 최대 `6.0 mm` ≤ `30 mm`).
- **전체 48개 GLB 용량 합계**: `16,074,096` 바이트 (**15.33 MB**).

## 5회차 확인 그림 (`art/samples/guns/cc0_*.png`, 총 13장, GLB 원본 재질 그대로 렌더)

- 종류별 8장: `cc0_01_pistol.png`, `cc0_02_revolver.png`, `cc0_03_smg.png`, `cc0_04_hunting_rifle.png`, `cc0_05_sniper_rifle.png`, `cc0_06_assault_rifle.png`, `cc0_07_pump_shotgun.png`, `cc0_08_double_shotgun.png`
- 부착물 1장: `cc0_09_attachments.png`
- 부착물 장착 확인 1장: `cc0_10_assembled.png` (CR-7·AR-S·P9·S308에 CC0 부착물을 내장 `socket_*` 좌표에 직접 결합)
- 가까이 3/4 확인 1장: `cc0_11_closeup.png` (K45, R8, CR-7+4배 조준경, KR-62)
- 4회차 vs 5회차 비교 1장: `cc0_12_r4_vs_r5.png` (K45, R8, CR-7, SG-6)
- 게임 3인칭 거리 확인 1장: `cc0_13_game_distance.png` (1.75 m 사람 키 막대 옆 8종 1:1 실제 크기, 4.0 m 원근 카메라)

## 5회차 기준 확인하지 못한 것

- Godot 4.7.2 에디터/게임 안에서 `assets/models/realpilot/cc0/items/*.glb` 실제 가져오기, glTF 표준 PBR 재질(1K JPEG baseColor·OpenGL normal·ORM occlusion/roughness/metallic)의 인게임 흐린 날 조명 반사감, 내장 자식 `socket_*` 노드 런타임 결합, 캐릭터 손 본 결합 자세(지시서 금지 규칙상 Godot 미실행).
- 모든 호환 총×부착물 조합 전수 개별 렌더(대표 4정 17개 부착 조합은 `cc0_10_assembled.png`로 육안 확인, 나머지 총은 내장 소켓 좌표·회전·이름 집합 자동 검증으로 확인).
- 사용자의 최종 미술 승인(자동 검사 통과는 미술 승인이 아니다).
