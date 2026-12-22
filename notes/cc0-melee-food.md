# cc0-melee-food 작업 메모

## 2026-12-12

### 사용자 결정
- 사용자 말(2026-12-12): "이 모델들 다 다운받아서 활용해줘 조금 더 디테일 하게 다듬어주고"
- 사용자 선택: "모델별 텍스처 1K", "근접 무기 21개,음식 10개"
- 단, 이번 작업 범위는 **게임에 이미 등록된 아이템 id 19종**(근접 무기 15 + 음식·음료 4)만 교체용 CC0 GLB로 제작한다. 새 아이템 추가는 게임 규칙 결정 사항이므로 남은 원본 13종은 보류하고 목록만 남긴다.

### 원본 팩 (로컬 읽기 전용 `<downloads>/3dmodelscc0/`, 저장소 미포함)
- 근접 무기: `free-cc0-melee-weapons-pack/x/MeleeWeaponsPack#1/` (CC0, https://3dmodelscc0.itch.io/free-cc0-melee-weapons-pack)
- 음식·음료: `free-cc0-food-drinks/x/Food&DrinksPack/` (CC0, https://3dmodelscc0.itch.io/free-cc0-food-drinks)

### 구현 및 기술 결정 (`tools/blender/cc0_items.py`)
1. **노멀 맵 방향 실측**:
   - 파일명에 `_DirectX`가 없는 6종(`Combat_Knife`, `Crowbar`, `FireAxe`, `Hammer`, `Katana`, `Tomahawk`)도 높이 맵(`*_Height.png`) 기울기와 노멀 R/G 상관관계를 계측한 결과 모두 DirectX 방향(`corr_x < 0`, `corr_y > 0`)임을 확인했다.
   - 따라서 노멀 맵이 있는 17종 전부의 초록 채널을 반전(`1 - G`)해 OpenGL 노멀로 통일했다.
2. **좌표·원점·크기**:
   - 근접 무기 15종: 손잡이 끝(butt, 하단 10% Z 구간) 단면 중심 = `(0, 0, 0)`, 손잡이→머리 = glTF `+Y`, 날/타격면 = glTF `+X`.
     - `Combat_Knife`·`Hammer`·`Tomahawk`: Z축 180° 회전(날/타격면을 `+X`로).
     - `Katana`: Z축 +90° 회전(볼록한 외날을 `+X`로).
     - `KitchenKnife`·`Machete`: Y축 −90° 회전(손잡이→끝을 `+Z`, 날을 `+X`로).
     - `Crowbar`: X축 −90° → Z축 +90°(고리 끝을 `+Z`, 굽은 쪽을 `+X`로).
     - `PoliceBaton`: Y축 180° 회전(짧은 손잡이 끝을 원점, 측면 손잡이를 `+X`, 긴 타격봉을 `+Z`로).
     - `Sledgehammer`: Z축 +90° 회전(망치 타격면을 `±X`로).
     - `Spade`: X축 −90° 회전(D형 손잡이를 원점, 삽날을 `+Z`, 날 폭을 `±X`로).
   - 음식 4종: 바닥 중심 원점, 위 `+Y`(glTF), 전면 라벨 `+Z`(glTF).
   - 길이: 그림체 A GLB 실측 긴 변 대비 `±15%` 이내 균일 스케일링(근접 무기 15종은 `−1.5% ~ +2.0%`, 통조림·우유는 `0.0%`, 테이크아웃 컵인 `coffee`는 그림체 A 커피캔 8.7cm 대비 `+12.0%`인 9.7cm).
3. **`melee_wooden_bat` 파생**:
   - `NailBat.fbx`의 15개 연결 컴포넌트 중 가장 큰 본체 1개만 유지해 못 14개 제거(3,072 → 720 tris).
   - 배럴 상단(`v ∈ [0.64, 1.00]`)의 못 구멍 자국과 노멀 패임을 같은 방망이 중단(`v ∈ [0.37, 0.68]`)의 실제 나무결로 복원.
4. **상표·문자 제거 및 디테일 보강**:
   - 음식 4종에서 실존 상표/로고/문자/영양성분표/바코드 전면 제거(`Beans`의 `BEAN FACTORY`/`ORIGINAL`, `Tuna`의 `CANNED TUNA`, `CoffeeCup`의 양쪽 UV 이음새 녹색 인어 왕관 로고, `Milk`의 `MILK`/`Lactose free`/`Lorem ipsum`).
   - 3D 오브젝트 좌표 맵을 기존 UV에 1샘플 베이크해 무기별 실제 3D 날선(`+X`)에 밝은 연마선, 손잡이 구간에 나선형 마찰·운동 테이프 및 손때, 금속 미세 긁힘·국부 산화 녹(혈흔 없음)을 적용.
   - `CoffeeCup`에는 골판지 크라프트 컵홀더(세로 골 노멀 + 에스프레소색 띠) 추가, `CannedFood`/`Canned_Tuna`는 캔 뚜껑·테두리 금속과 종이 라벨 ORM 분리, `Milk`는 왁스 종이팩 미세 노멀·거칠기 합성.
5. **JPEG 재인코딩 & 검증**:
   - `node tools/glb_reencode_jpeg.mjs`로 19개 GLB 전체의 내장 JPEG(각 3장)를 `magick`으로 재인코딩.
   - 자동 검증(`--verify-only`) 및 5장 미리보기 렌더(`art/samples/cc0_items/*.png`, 모두 ≤1280px) 육안 검수 완료.
   - 1차 렌더 검수에서 발견한 glTF 임포트 `rotation_mode='QUATERNION'` 문제, 커피 컵 뒷면 UV 이음새 2px 녹색 잔여물, 음식 시트 기울기 보정을 수정 후 재빌드·재인코딩·재검증 완료.

### 남은 원본 (게임 아이템 미등록으로 이번 작업 제외, 13종)
- 근접 무기 7종: `Dagger`, `Kunai`, `MedievalMace`, `MedievalWarhammer`, `TireIron`, `Tomahawk_Modern`, `TwoHandedAxe`
- 음식 6종: `FrozenPizza`, `Hamburger`, `HotDog`, `IceCream`, `Pizza`, `Sushi`

## 2026-12-12 조정자 (검증·추가 작업)
- 사용자 선택 "옆으로 눕히기 (Recommended)": 바닥에 떨어진 총(gun_*)은 WorldItemMarkers 에서 왼쪽 옆면을 바닥에 대고 오른쪽 면이 위로 눕는다(GROUND_GUN_BASIS). 부착물·탄약은 그대로 선다.
- tools/realpilot_view.gd grip 모드에 ZSS_REALPILOT_WEAPONS(근접 무기 2개) 추가, 줄마다 환경 세트를 맞춘다(CC0 는 실사판 세트에서만 쓰인다).
- Godot import: 새 GLB 19개 오류 0(텍스처 57장 추출). 실제 창 캡처로 손잡이 방향(+Y)·날 방향 확인.

## 2026-12-22 조정자 (main 0e772da 위로 옮김)
- 충돌 없음. 옮긴 뒤 바뀐 내용은 이전 커밋과 같다.
- 전체 검사를 나눠 실행(테스트 파일 253개를 한 번씩, 그다음 test_changed_selftest 와 smoke_test 를 따로): 2180개 통과, 실패 0, 스모크 7 PASS, "resources still in use" 0. `tools/check.sh` 를 한 번에 돌리지는 않았다.
- 실제 창에서 WorldItemMarkers 로 19종과 총 4종을 바닥에 놓아 확인: 뜨거나 묻힌 것 없음.
- 실제 창에서 실사 생존자(여·남)에게 근접 무기 15종을 쥐여 확인(휘두르기 0.333초 정지 화면): 15종 모두 새 모델로 나온다.
- 남은 문제(이 브랜치가 만든 것이 아님): 생존자 GLB의 `hands` 메시는 모든 정점이 손목뼈 `mixamorig_RightHand` 에 묶여 있고 손가락뼈 가중치가 없다(notes/survivor-rig.md 의 "손은 손목을 따라 움직인다"). 그래서 휘두르기 동작의 손가락 굽힘이 나타나지 않는다. 남자는 손을 편 채 무기가 손목 쪽에 걸치고, 여자는 손바닥에 놓이지만 감싸 쥐지 못한다. 고치려면 손 메시(장갑 포함)에 손가락뼈 가중치를 넣어야 한다. 별도 작업으로 사용자에게 제안했다.
