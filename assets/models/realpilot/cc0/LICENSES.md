# CC0 Assets License Notice (`assets/models/realpilot/cc0/`)

## 1. Free CC0 Guns & Explosives Pack (총기·부착물 48종)

- **원본 팩 이름**: Free CC0 Guns & Explosives Pack (제작자: `3dmodelscc0`)
- **배포 주소**: https://3dmodelscc0.itch.io/free-cc0-guns-explosives-pack
- **라이선스**: CC0 1.0 Universal (Public Domain Dedication) — 배포 페이지에 `"all offered under a CC0 public domain license"` 명시.
- **내려받은 날짜**: 2026-12-12
- **원본 보관 정책**: 원본 압축 파일·FBX·2K PNG 텍스처는 이 저장소에 넣지 않았다. `tools/blender/cc0_guns.py`가 로컬 읽기 전용 폴더(`<downloads>/3dmodelscc0/...`)를 입력으로 받아 가공된 GLB만 생성한다.

### 원본에서 사용한 모델 (총 8종, 폭발물·신호탄 제외)

- `AK-47/AK47.fbx` (+ 2K PBR PNG)
- `M4A1/M4A1.fbx` (+ 2K PBR PNG)
- `Sniper/Sniper.fbx` (+ 2K PBR PNG, 본체 및 분리된 `Scope`)
- `Shotgun/Shotgun.fbx` (+ 2K PBR PNG)
- `Luger/Luger.fbx` (+ 2K PBR PNG)
- `Pistol_MK/Makarov.fbx` (+ 2K PBR PNG)
- `GreaseGun/Grease_Gun.fbx` (+ 2K PBR PNG)
- `Suomi_KP/Suomi_KP.fbx` (+ 2K PBR PNG)

### 가공 및 변경 내역 (`tools/blender/cc0_guns.py`)

1. **좌표·크기·원점·소켓 표준화**:
   - 모든 모델을 Godot/glTF 규칙(총구 `−Z`, 위 `+Y`, 오른쪽 `+X`, Blender 기준 총구 `+Y`·위 `+Z`)으로 정렬하고, `Sniper`의 상향 기울기(`10.641°`) 보정 및 `Luger` `180°` 반전을 적용했다.
   - 원점을 손잡이 가운데·방아쇠 높이(부착물은 장착면)로 맞추고, 4회차 §2 실제 총기 길이 범위와 1회차 슬롯 표에 맞춰 자식 `socket_muzzle/top/under/magazine/stock` 빈 오브젝트를 내장했다.
2. **실존 총기 각인·문자·문양 제거**:
   - `AK-47` 노멀·색상 맵의 키릴 조정간 문자(`ЕА`/`АВ`), `M4A1` 노멀 맵의 `SAFE` 및 조정간 각인, `Makarov` 손잡이 양면의 별 문양 메달리온을 주변 표면·체커링으로 덮어 제거했다.
3. **35정 + 부착물 13개 변형 및 재질 가공**:
   - 위 8종을 바탕으로 총열 길이 조정, 개머리판 제거(개머리 슬롯 `S` 보유 5종), 불펍 재배치(`gun_bp3_bullpup`), 분리 부품 정비(`Makarov`/`Luger`/`Sniper` 탄창 안착, `Sniper` 기본 조준경 분리 후 `att_scope_2x/4x/8x`로 활용), 텍스처 조각(UV 패치) 방식의 레일·소염기·손잡이·방열판·개머리 어댑터 추가, 재질별 색상·마감(블루잉·파커라이징·스테인리스·흑색/FDE/OD 폴리머·호두나무 이식) 변형을 적용했다.
   - 원본 팩에 없는 9정(리볼버 4, 쌍열 산탄총 4, 레버액션 1)과 조준경 외 부착물 10개는 4회차 도형(`tools/blender/realpilot_guns_rp.py`)을 출발점으로 삼아 이 CC0 팩의 실제 금속·나무·폴리머·가죽 텍스처 조각을 입히고 Cycles CPU로 새 1K 아틀라스(BaseColor, OpenGL Normal, ORM + Cycles AO)를 구웠다.
4. **glTF 텍스처 최적화 및 규격 통일**:
   - DirectX 방향 노멀 6종(`AK-47`, `M4A1`, `Sniper`, `Shotgun`, `Luger`, `GreaseGun`)의 초록 채널을 뒤집어 전부 OpenGL 방향 노멀로 통일했다(`Makarov`·`Suomi_KP`는 원본이 이미 OpenGL).
   - 2K 원본 텍스처를 1024×1024 JPEG 3장(`baseColor`, `normal`, `ORM[R=AO, G=Roughness, B=Metallic]`)으로 변환해 GLB 내부에 내장했다. 모든 48개 GLB는 단일 메시·단일 재질·정점 색 없음 규격을 따른다.

---

## 2. Free CC0 Melee Weapons Pack (근접 무기 15종)

- **원본 팩 이름**: Free CC0 Melee Weapons Pack (`MeleeWeaponsPack#1`, 제작자: `3dmodelscc0`)
- **배포 주소**: https://3dmodelscc0.itch.io/free-cc0-melee-weapons-pack
- **라이선스**: CC0 1.0 Universal (Public Domain Dedication) — 배포 페이지에 CC0 퍼블릭 도메인 명시.
- **내려받은 날짜**: 2026-12-12
- **원본 보관 정책**: 원본 압축 파일·FBX·2K PNG 텍스처는 이 저장소에 넣지 않았다. `tools/blender/cc0_items.py`가 로컬 읽기 전용 폴더(`<downloads>/3dmodelscc0/...`)를 입력으로 받아 가공된 GLB만 생성한다.

### 원본에서 사용한 모델 (14종 원본 → 게임 아이템 15종)

- `Combat_Knife/Combat_Knife.fbx` → `melee_hunting_knife.glb`
- `Crowbar/Crowbar.fbx` → `melee_crowbar.glb`
- `FireAxe/FireAxe.fbx` → `melee_fire_axe.glb`
- `Hammer/Hammer.fbx` → `melee_hammer.glb`
- `Katana/Katana.fbx` → `melee_katana.glb`
- `KitchenKnife/KitchenKnife.fbx` → `melee_kitchen_knife.glb`
- `Machete/Machete.fbx` → `melee_machete.glb`
- `NailBat/NailBat.fbx` → `melee_nail_bat.glb` (원본 못 유지) 및 `melee_wooden_bat.glb` (못 14개 분리 제거 + 텍스처 못 자국 나무결 복원)
- `PoliceBaton/PoliceBaton.fbx` → `melee_baton.glb`
- `Rusty_pipe/RustyPipe.fbx` → `dev_melee_pipe.glb`
- `Sledgehammer/SledgeHammer.fbx` → `melee_sledgehammer.glb`
- `Spade/Spade.fbx` → `melee_shovel.glb`
- `Spear/Spear.fbx` → `melee_spear.glb`
- `Tomahawk/Tomahawk.fbx` → `melee_hatchet.glb`

(미사용 원본 7종 — 현재 게임 아이템 미등록으로 보류: `Dagger`, `Kunai`, `MedievalMace`, `MedievalWarhammer`, `TireIron`, `Tomahawk_Modern`, `TwoHandedAxe`)

### 가공 및 변경 내역 (`tools/blender/cc0_items.py`)

1. **축·원점·크기 표준화**:
   - 모든 근접 무기를 그림체 A 규격(손잡이 끝 단면 중심 = 원점, 손잡이→머리 = glTF `+Y`, 날·도끼날·망치 타격면 = glTF `+X`)으로 회전·정렬했다.
   - 그림체 A GLB의 긴 변 대비 `±15%` 이내(실제 `−1.5% ~ +2.0%`)로 균일 스케일링해 손 쥐는 위치와 휘두르기 비율을 맞췄다.
2. **나무 방망이(`melee_wooden_bat`) 파생 가공**:
   - `NailBat.fbx`의 연결 컴포넌트 중 못 14개 메시를 제거하고 본체만 남겼으며, 배럴 상단의 못 구멍·탄 자국 및 노멀 패임을 같은 방망이 중단의 실제 나무결로 덮었다.
3. **표면 디테일 보강(혈흔 미사용)**:
   - 날 붙은 무기(`melee_hunting_knife`, `melee_kitchen_knife`, `melee_machete`, `melee_katana`, `melee_fire_axe`, `melee_hatchet`, `melee_spear`, `melee_shovel`)의 실제 `+X` 날선/끝단에 밝은 연마선(고금속·저거칠기)을 추가했다.
   - 생존 장비 성격에 맞게 `dev_melee_pipe`, `melee_crowbar`, `melee_wooden_bat`, `melee_nail_bat`, `melee_fire_axe`, `melee_sledgehammer` 손잡이에 나선형 마찰·운동 테이프(노멀 겹침 릿지 포함)를 감고, 나머지 손잡이에는 손때·마모·미세 긁힘·국부 산화 녹을 더했다.
4. **노멀 방향 통일 및 1K PBR 규격**:
   - 14종 원본 노멀 맵의 높이 맵 기울기 대조 결과 전부 DirectX 방향임을 확인하고 초록 채널을 반전해 OpenGL 노멀로 통일했다.
   - 1024×1024 JPEG 3장(`baseColor`, OpenGL `normal`, `ORM[R=AO, G=Roughness, B=Metallic]`)으로 묶어 내장하고, `tools/glb_reencode_jpeg.mjs`로 Godot 4.7.2 호환 JPEG 재인코딩을 적용했다.

---

## 3. Free CC0 Food & Drinks Pack (음식·음료 4종)

- **원본 팩 이름**: Free CC0 Food & Drinks Pack (`Food&DrinksPack`, 제작자: `3dmodelscc0`)
- **배포 주소**: https://3dmodelscc0.itch.io/free-cc0-food-drinks
- **라이선스**: CC0 1.0 Universal (Public Domain Dedication) — 배포 페이지에 CC0 퍼블릭 도메인 명시.
- **내려받은 날짜**: 2026-12-12
- **원본 보관 정책**: 원본 압축 파일·FBX·2K PNG 텍스처는 이 저장소에 넣지 않았다. `tools/blender/cc0_items.py`가 로컬 읽기 전용 폴더(`<downloads>/3dmodelscc0/...`)를 입력으로 받아 가공된 GLB만 생성한다.

### 원본에서 사용한 모델 (4종)

- `Canned_Food/CannedFood.fbx` (단일 캔 메시 `CannedFood` 선택 + `tex/Beans_Base_Color.png`, `tex/CannedFood_Normal_DirectX.png`) → `canned_beans.glb`
- `Canned_Tuna/Canned_Tuna.fbx` (`DefaultMaterial_Base_Color.png`, `DefaultMaterial_Normal_DirectX.png`) → `canned_tuna.glb`
- `CoffeeCup/CoffeeCup.fbx` (`CoffeeCup_Base_Color.png`, `Normal_DirectX`, `Roughness`, `Height`) → `coffee.glb`
- `Milk/Milk.fbx` (`Mat_Base_Color.png`) → `milk.glb`

(미사용 원본 6종 — 현재 게임 아이템 미등록으로 보류: `FrozenPizza`, `Hamburger`, `HotDog`, `IceCream`, `Pizza`, `Sushi`)

### 가공 및 변경 내역 (`tools/blender/cc0_items.py`)

1. **상표·문자·로고·바코드 제거**:
   - `canned_beans`: `BEAN FACTORY`, `ORIGINAL`, 영양성분표, 바코드를 주변 텍스처로 덮어 제거하고 글자 없는 단순 띠 장식만 남겼다(콩 사진 유지).
   - `canned_tuna`: `CANNED TUNA` 문자, 영양성분표, 바코드를 제거하고 짙은 남색 리본에 얇은 금색 실선만 남겼다(참치 그림 유지).
   - `coffee`: 양쪽 UV 이음새에 걸쳐 있던 녹색 인어 왕관 로고를 완전히 제거하고, 글자 없는 골판지 크라프트 컵홀더(세로 골 노멀·에스프레소색 띠)와 컵 상단 미세 커피 자국을 추가했다.
   - `milk`: `MILK`, `Lactose free`, 영양성분표, 바코드, `Lorem ipsum` 문구를 모두 제거하고 글자 없는 파란 띠·우유 물보라·젖소 그림만 남겼다.
2. **축·원점·크기·PBR 합성**:
   - 바닥 중심 원점, 위 `+Y`(glTF) 규칙을 적용하고, 그림체 A 대비 긴 변 `±15%` 이내(`canned_beans` 11.1cm, `canned_tuna` 8.4cm, `coffee` 9.7cm, `milk` 21.5cm)로 맞췄다.
   - 누락된 PBR 맵을 합성했다: 통조림 2종은 캔 뚜껑·테두리 금속(`M=0.88~0.90`)과 종이 라벨(`M=0.0`)을 분리하고, `milk`는 왁스 코팅 종이팩 미세 노멀·거칠기(`0.48~0.60`)·바닥 모서리 사용감을 생성했다. DirectX 노멀은 전부 OpenGL로 변환하고, `tools/glb_reencode_jpeg.mjs`로 재인코딩했다.
