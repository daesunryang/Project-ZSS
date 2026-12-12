# CC0 Firearms & Attachments Asset License Notice (`assets/models/realpilot/cc0/`)

## 원본 팩 정보

- **원본 팩 이름**: Free CC0 Guns & Explosives Pack (제작자: `3dmodelscc0`)
- **배포 주소**: https://3dmodelscc0.itch.io/free-cc0-guns-explosives-pack
- **라이선스**: CC0 1.0 Universal (Public Domain Dedication) — 배포 페이지에 `"all offered under a CC0 public domain license"` 명시.
- **내려받은 날짜**: 2026-12-12
- **원본 보관 정책**: 원본 압축 파일·FBX·2K PNG 텍스처는 이 저장소에 넣지 않았다. `tools/blender/cc0_guns.py`가 로컬 읽기 전용 폴더를 입력으로 받아 가공된 GLB만 생성한다.

## 원본에서 사용한 모델 (총 8종, 폭발물·신호탄 제외)

- `AK-47/AK47.fbx` (+ 2K PBR PNG)
- `M4A1/M4A1.fbx` (+ 2K PBR PNG)
- `Sniper/Sniper.fbx` (+ 2K PBR PNG, 본체 및 분리된 `Scope`)
- `Shotgun/Shotgun.fbx` (+ 2K PBR PNG)
- `Luger/Luger.fbx` (+ 2K PBR PNG)
- `Pistol_MK/Makarov.fbx` (+ 2K PBR PNG)
- `GreaseGun/Grease_Gun.fbx` (+ 2K PBR PNG)
- `Suomi_KP/Suomi_KP.fbx` (+ 2K PBR PNG)

## 가공 및 변경 내역 (`tools/blender/cc0_guns.py`)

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
