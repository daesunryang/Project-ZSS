# 캐릭터 사실감 2단계 시험판

2026-11-30 · `art-real-pilot` · 기준 `a04d83d` (`art-actors`) · 메인에 넣지 않는 비교용

## 사용자가 정한 것

> "좀 더 캐릭터를 리얼리티하게 어렵나"

조정자가 1단계(그림체 A 안에서 텍스처 없이 다듬기)와 2단계(MPFB2/MakeHuman CC0 몸 + ambientCG·Poly Haven CC0 사진 텍스처, 선택으로 Mixamo, 그림체가 바뀜)를 설명하고, 사람 하나와 좀비 하나만 2단계 방식으로 만들어 지금 거리 장면에 세워 1단계와 비교하는 작은 시험을 제안했다. 메인에는 넣지 않는다.

> "2단계 진행하자"

같은 날 추가로:

> "로그인이 필요해도 무료로 저작권 문제 없이 상업적으로 쓸 수 있으면 나한테 추천해도 돼"

에이전트는 로그인하지 않는다. 로그인이 필요한 무료·상업 사용 가능 소재는 사용자가 직접 받아 준다(아래 "사용자가 받아 주면 좋을 것").

## 받은 것과 설치한 것

원본은 저장소 밖 `C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads/`에만 있다.

| 파일 | 출처 주소 | 라이선스 | 날짜 |
| --- | --- | --- | --- |
| `mpfb/add-on-mpfb-v2.0.18.zip` | https://extensions.blender.org/add-ons/mpfb/ | 도구 GPL-3.0-or-later(저장소에 안 넣음), 번들 기본 메시·타깃 CC0 | 2026-11-30 |
| `makehuman_system_assets/makehuman_system_assets_cc0.zip` | https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip | CC0 (에셋 147개 머리말 전부 확인) | 2026-11-30 |
| `ambientcg/Leaking003_1K-JPG.zip` | https://ambientcg.com/get?file=Leaking003_1K-JPG.zip | CC0 1.0 | 2026-11-30 |
| `ambientcg/Ground054_1K-JPG.zip` | https://ambientcg.com/get?file=Ground054_1K-JPG.zip | CC0 1.0 | 2026-11-30 |
| `ambientcg/Fabric061_1K-JPG.zip` | https://ambientcg.com/get?file=Fabric061_1K-JPG.zip | CC0 1.0 | 2026-11-30 |

- 설치: Blender 5.3에 MPFB 2.0.18 하나. `blender --command extension install-file -r user_default -e add-on-mpfb-v2.0.18.zip`로 넣었고 위치는 `%APPDATA%/Blender Foundation/Blender/5.3/extensions/user_default/mpfb`다. MPFB가 첫 실행 때 `…/5.3/mpfb/config/log_levels.json`과 `…/extensions/.user/user_default/mpfb/`(빈 data·config·cache·logs 폴더)를 만들었다. 다른 프로그램은 설치하지 않았다.
- MakeHuman 에셋은 Blender 프로필에 넣지 않고 내려받은 폴더에서 경로로 직접 읽는다.
- 건너뛴 것: CC-BY 등 CC0가 아닌 에셋은 받지 않았다(시스템 묶음은 전부 CC0). Mixamo·Poly Haven·AI 생성·유료 에셋은 쓰지 않았다. 파일별 표는 `assets/models/realpilot/LICENSES.md`에 있다.

## 만든 것

`tools/blender/realpilot_characters.py`(실행법은 파일 머리말)가 `assets/models/realpilot/person.glb`, `zombie.glb`를 만든다.

- 몸: MPFB `create_human`(남성, 동아시아계, 사람은 근육 0.62·체중 0.52, 좀비는 근육 0.30·체중 0.22·나이 0.62). 키는 그림체 A와 같은 1.75m로 맞췄다.
- 사람: `male_casualsuit05`(재킷·셔츠·청바지), `shoes03`(목 있는 구두, 부츠 대신), `short04` 머리. 재킷에 ambientCG `Fabric061` 직조 무늬를 얹었다.
- 좀비: 같은 방식의 마른 몸, `male_casualsuit04`(티셔츠·청바지), `shoes02`, `short02`. 피부는 같은 사진 피부를 채도를 낮추고 회녹색으로 바꾼 뒤 멍 얼룩과 흙(`Ground054`)을 얹었다. 옷은 `Leaking003` 얼룩으로 때와 마른 피를 넣었다. 왼쪽 정강이·배·왼쪽 어깨의 옷감을 실제로 잘라내고 그 밑 피부를 다시 보이게 했다. 입·손·상처의 피는 정점 색으로 칠했다. 눈은 흐리게, 머리는 군데군데 빠지게 했다.
- 뼈대: MPFB `game_engine` 뼈대(53개)로 팔을 그림체 A의 차렷 자세로 내리고 손가락을 구부린 뒤 그 모양을 굳혔다. 그다음 그림체 A와 같은 이름의 뼈(`b_root`, `b_torso`, `b_head`, 팔·다리 8개, 사람만 `b_hand_r`)를 몸의 관절 자리에 맞춰 만들고 MPFB 가중치를 합쳐 옮겼다. 동작은 `assets_style_a_actors.py`의 `animate()`를 그대로 불러 같은 이름(`idle`·`walk`·`run`·`swing`·`lie`·`prone`, 좀비 `idle`·`walk`·`attack`·`lie`)과 같은 길이로 구웠다. 포복 발목 변형(`prone_feet`)도 같은 함수를 썼다.
- 메시: 캐릭터마다 스킨 메시 `body` 하나와 원거리 `lod_body` 하나. 표면은 둘(피부, 옷·신발·머리·눈·눈썹·속눈썹을 한 장에 모은 것)이다. 옷 쪽 표면은 알파 가위(glTF MASK)와 양면이다.

| | 근거리 삼각형 | 원거리 삼각형 | 텍스처 | GLB 크기 |
| --- | ---: | ---: | --- | ---: |
| `person.glb` | 14,599 | 2,899 | 1024×1024 두 장 | 3.0MB |
| `zombie.glb` | 14,600 | 2,900 | 1024×1024 두 장 | 3.5MB |

GLB를 Node.js로 읽어 센 값이다. 예산(근거리 15,000 이하, 원거리 3,000 이하, 텍스처 1024 이하)은 `character_presentation_test.gd`의 새 테스트가 지킨다. MPFB 원본은 몸 15,816 + 옷 5,996 + 신발 4,128 등 약 27,700삼각형이어서 몸 0.50, 옷 0.62, 신발 0.34 비율로 줄였다. 이빨(7,120삼각형)은 뺐다. 노멀맵은 넣지 않았다.

## 게임 연결

- `ClientPresentationSettings.actor_model_set`(`"style_a"` 기본, `"realpilot"`)을 추가했다. 기본값에서는 지금까지와 똑같이 동작한다.
- `StyleAModels.pilot_actor_scene_for()`가 시험판 GLB를 읽고, `StyleAActor.create()`가 그것을 먼저 시도한 뒤 없으면 기존 순서로 내려간다. 거리 전환·명중 번쩍임·밀림·멈춤·쓰러짐·무기 부착은 기존 코드 그대로다.
- 시험판은 사람 한 벌, 좀비 한 벌뿐이다. 옷·머리 교체와 피부·옷 색 선택은 적용되지 않는다(체형·키 배율만 적용). 그래서 `"realpilot"`으로 켜면 모든 사람과 모든 좀비가 같은 모습이다.
- 켜는 법: `data/tuning/client_presentation_settings.tres`에 `actor_model_set = "realpilot"` 한 줄. 커밋에는 넣지 않았다(기본 `style_a`).

## 화면

`tools/realpilot_view.gd`가 게임의 흐린 낮 설정(`environment_mood_settings.tres`)과 `client_view.tscn`의 해 방향으로 1600×900 화면을 찍는다. 1단계 화면을 찍은 스크립트와 카메라 수치는 저장소에 남아 있지 않아서, 1단계 PNG를 보고 구도를 다시 잡았다. 거리 장면도 그림체 A 건물 조각으로 다시 조립한 것이며 게임의 실제 마을은 아니다.

| 파일 | 내용 |
| --- | --- |
| [compare_lineup.png](../art/samples/realpilot/compare_lineup.png) | 왼쪽 둘 1단계 사람·좀비, 오른쪽 둘 시험판 사람·좀비 |
| [realpilot_closeup.png](../art/samples/realpilot/realpilot_closeup.png) | 같은 순서의 얼굴 |
| [realpilot_street.png](../art/samples/realpilot/realpilot_street.png) | 저폴리 집 거리에 선 시험판 사람 둘·좀비 둘 |
| [style_a_street.png](../art/samples/realpilot/style_a_street.png) | 같은 카메라, 1단계 캐릭터 |
| [realpilot_grip.png](../art/samples/realpilot/realpilot_grip.png) | 휘두르기 접촉 키에서 방망이·도끼. 왼쪽 둘 1단계, 오른쪽 둘 시험판 |
| [realpilot_game_attack.png](../art/samples/realpilot/realpilot_game_attack.png) | 실제 게임 창(로컬 서버 접속, `tools/capture_view.gd`), 맨손 휘두르기 중 |
| [realpilot_game_attack_frames.png](../art/samples/realpilot/realpilot_game_attack_frames.png) | 같은 접속의 휘두르기 네 프레임을 가운데만 확대 |
| [realpilot_game_prone.png](../art/samples/realpilot/realpilot_game_prone.png) | 실제 게임 창, 엎드리기 |

실제 게임 창에서 걷는 장면은 찍지 못했다. `capture_view.gd`의 `press`는 한 프레임만 누르기 때문에 이동 키를 계속 누를 수 없다. 걷는 자세는 거리 장면(가운데 사람, 오른쪽 좀비)에서 확인했다.

### 직접 열어 본 평가

좋은 점

- 옷이 가장 달라졌다. 재킷 주머니·깃, 청바지 물빠짐, 티셔츠 그림이 가까이서 진짜 옷처럼 보인다.
- 몸 비율과 어깨·손이 사람 같다. 손가락이 다섯 개로 나뉘어 있다.
- 좀비의 찢어진 옷 밑으로 피부와 상처가 보이고, 회녹색 피부와 피 얼룩으로 사람과 한눈에 구분된다.
- 기존 동작(걷기·휘두르기·엎드리기·눕기)이 그대로 돌아가고 무기가 오른손에 붙는다.

어색한 점

- 얼굴이 가장 약하다. 무표정에 눈이 가늘고 어두워서 마네킹 같다. 속눈썹이 굵게 뭉쳐 보이고 눈썹은 가늘다. 좀비 얼굴은 사람 얼굴에 색만 바꾼 정도라 무섭기보다 아픈 사람처럼 보인다. 입가의 피는 붉은 코·뺨처럼 번져 보인다.
- 머리카락은 판에 그린 그림이라 이마선이 딱딱하고 가발 같다. 좀비의 빠진 머리는 한쪽이 뚝 잘린 모양이다.
- 집과 어울리지 않는다. 집·나무·바위는 단색 면인데 캐릭터만 사진 질감이라 다른 게임에서 가져온 것처럼 보인다(`realpilot_street.png`와 `style_a_street.png` 비교).
- 어두운 분위기에서 잘 안 보인다. 짙은 회색 재킷과 남색 티셔츠가 어두운 땅에 묻힌다. 1단계의 밝은 단색 옷이 게임 거리에서는 더 잘 읽힌다.
- 동작이 몸에 비해 뻣뻣하다. 뼈가 11~12개(척추 하나, 손가락 뼈 없음)라서 사실적인 몸에 인형 같은 움직임이 붙는다. 손가락은 반쯤 쥔 채 고정이라 무기 손잡이를 완전히 감싸지 못하고, 맨손 휘두르기에서는 손이 펴진 듯 보인다.
- 어깨를 내린 자세로 굳혀서 재킷 어깨가 조금 부풀어 보이고, 좀비의 찢어진 옷 가장자리는 삼각형 톱니 모양이다.
- 한 벌뿐이다. 켜면 모두 같은 얼굴·같은 옷이다.

## GPU 시간

Windows, RTX 2060, Godot 4.7.2 Vulkan Forward+, 1600×900 창, VSync 끔. 카메라에서 8~11m에 걷는 좀비 20마리, 25~47.5m에 200마리. 바닥·해 그림자·안개·SSAO는 게임 설정 그대로이고 두 조건이 같은 장면이다. 120프레임 뒤 240프레임을 `RenderingServer.viewport_get_measured_render_time_gpu()`로 쟀다(`ZSS_REALPILOT_MODE=perf`). 각 두 번 실행.

| 조건 | 중앙값 | 95백분위 | 프레임 전체 삼각형(그림자 포함) 중앙값 | 드로 콜 중앙값 |
| --- | ---: | ---: | ---: | ---: |
| 1단계(`style_a`) 1회 | 0.873ms | 0.882ms | 861,671 | 555 |
| 1단계 2회 | 0.873ms | 0.885ms | 861,671 | 555 |
| 시험판(`realpilot`) 1회 | 1.157ms | 1.476ms | 1,558,068 | 1,105 |
| 시험판 2회 | 1.413ms | 1.706ms | 1,558,068 | 1,105 |

시험판은 중앙값이 1.3~1.6배, 드로 콜이 2배(표면 둘), 삼각형이 1.8배다. 시험판은 실행마다 값이 더 흔들렸다. 삼각형·드로 콜 수는 그림자 패스를 포함한 프레임 전체 값이라 1단계 기록(`notes/assets-style-a-actors-realism.md`)의 "표시 패스" 값과 직접 비교할 수 없다. 다른 GPU와 실제 월드의 256마리는 재지 않았다.

## 검사

- Blender 5.3 배경 모드에서 생성기를 끝까지 실행했다. GLB를 Node.js로 읽어 메시·표면·뼈·클립 이름, 알파 방식(MASK), 좀비의 정점 색을 확인했다.
- Godot 4.7.2 헤드리스 가져오기 종료 코드 0.
- `tools/run_tests.sh --files=actor,visual,presentation,combat_feel,project_scripts_compile,test_tiers,test_changes`: 13개 파일, 136개 통과, 실패 0. 새 테스트 둘(기본값이 `style_a`이고 모르는 이름을 거절, 시험판이 기존 캐릭터 코드로 돌아가고 예산을 지킴)이 들어 있다.
- `tools/test_changed_selftest.sh` 통과. 전체 `tools/check.sh`는 돌리지 않았다(시험판).
- 실제 게임 창 확인은 로컬 서버(`--save-root=user://realpilot_capture_saves/…`)에 접속해 했고 서버·클라이언트 모두 종료 코드 0이었다. 이때만 설정 파일에 `actor_model_set = "realpilot"`을 넣었다가 되돌렸다. 시험용 저장 폴더 `%APPDATA%/Godot/app_userdata/LAST HAVEN/realpilot_capture_saves/`는 남아 있다.

## 더 가려면 사용자가 정할 것

1. 그림체를 바꿀지. 캐릭터만 사실적으로 가면 집과 따로 논다. 가려면 집·나무·땅도 텍스처로 다시 만들어야 하고(건물 조각 60여 개, 지형 색), 그만큼 일이 크다.
2. 얼굴 수준. 지금 얼굴은 MakeHuman 기본형이다. 표정·얼굴형을 여러 개 만들고 좀비 전용 얼굴(벌어진 입, 이빨, 패인 볼)을 넣을지.
3. 동작. 지금 뼈 11~12개 동작을 계속 쓸지, 사실적인 뼈대(50개 안팎)와 모션캡처 동작으로 바꿀지. 바꾸면 `style_a_actor.gd`의 무기 부착·연출 코드도 손봐야 한다.
4. 종류. 옷·머리·피부를 지금처럼 골라 입히려면 사람·좀비마다 여러 벌을 만들어야 하고 텍스처 용량이 늘어난다(지금 캐릭터 하나에 약 3MB).
5. 성능 여유. RTX 2060에서 220마리 기준 프레임당 0.3~0.5ms가 늘었다. 낮은 사양 목표가 있으면 원거리 메시를 더 줄이거나 표면을 하나로 합쳐야 한다.

### 사용자가 받아 주면 좋을 것

3번에서 모션캡처로 가기로 하면, Mixamo(https://www.mixamo.com, Adobe 계정 로그인 필요, 무료, 상업 사용 가능 — 받기 전에 사이트의 FAQ에서 조건을 한 번 확인)에서 아래를 받아 `C:/Users/박서준/Desktop/클로드/Project-ZSS-downloads/mixamo/`에 넣어 주면 된다.

- 받는 설정: Format `FBX Binary (.fbx)`, Skin `Without Skin`, Frames per Second `30`, Keyframe Reduction `none`. 걷기·달리기는 `In Place`에 체크.
- 뼈대 기준용 한 개만 `With Skin`으로: 캐릭터 `Y Bot`의 `T-Pose`.
- 아래는 Mixamo 검색창에 넣을 이름이다(사이트의 실제 이름이 조금 다를 수 있으니 비슷한 것을 고르면 된다).
- 사람: `Idle`(또는 `Breathing Idle`), `Walking`, `Running`, `Standing Melee Attack Horizontal`(방망이 휘두르기), `Standing Melee Attack Downward`(도끼 내려치기), `Dying`(쓰러짐) 또는 `Falling Back Death`, `Prone Idle`, `Prone Forward`(낮은 포복), `Stand To Prone`.
- 좀비: `Zombie Idle`, `Zombie Walk`, `Zombie Running`, `Zombie Attack`, `Zombie Biting`, `Zombie Dying`, `Zombie Reaction Hit`.

로그인 없이 쓸 수 있는 대안은 CMU 모션캡처(BVH 변환본)다. 이번 시험판에서는 받지 않았고 라이선스도 아직 확인하지 않았다.

## Mixamo 동작 입히기 (2026-11-30 추가)

> "mixamo 연결해서 해"
>
> "동작 받아서 입혀"

사용자가 Adobe 계정으로 직접 받은 Mixamo 동작을 시험판 사람·좀비에 입혔다. 위 "게임 연결"·"직접 열어 본 평가"의 뼈 11~12개 동작 이야기는 이 절로 바뀐다. 기본 설정은 계속 `"style_a"`다.

### 받은 파일 확인

폴더에는 FBX가 17개 있다(전달받은 목록은 18개라고 했지만 이름은 17개였고 파일도 17개다). Blender에서 하나씩 열어 길이, 골반 높이, 이동 거리, 척추 기울기를 쟀다.

| 파일 | 프레임 | 잰 결과 | 판정 |
| --- | ---: | --- | --- |
| Breathing Idle | 299 | 제자리, 골반 1.00~1.03m | 맞음 |
| Male Standard Walk | 38 | 제자리 걷기 | 맞음 |
| Unarmed Run Forward | 25 | 제자리 달리기 | 맞음 |
| Axe Attack Right To Left | 73 | 오른손이 22~31프레임에 앞을 가로지름 | 맞음 |
| Hit Reaction | 14 | 머리가 약 10cm 흔들렸다 돌아옴 | 맞음 |
| Dying Falling Backward | 79 | 골반 0.88→0.16m, 뒤로 0.95m | 맞음 |
| Crouch Walk Forward | 35 | 골반 0.77~0.85m, 제자리 | 맞음 |
| Prone Forward | 71 | 골반 0.11~0.22m, 제자리 | 맞음 |
| Pick Up One Hand | 104 | 골반이 0.95m까지만 내려감 | 이름은 맞지만 바닥이 아니라 허리 높이에서 집는 동작 |
| Zombie Standing Idle | 131 | 제자리 | 맞음 |
| Zombie Walk | 122 | 제자리, 4초 주기 | 맞음 |
| Zombie Running | 25 | 제자리 | 맞음 |
| Zombie Swipe Attack | 80 | 오른손이 28~34프레임에 앞을 가로지름 | 맞음 |
| Zombie Biting Ground | 209 | 골반 0.94→0.37→0.94m | 맞음 |
| Zombie Reaction Hit Stumble Back | 66 | 선 채로 뒤로 0.74m 비틀거림 | 맞음 |
| **Zombie Dying Forward** | 66 | 위 파일과 모든 뼈 자세가 프레임마다 같음(자세 해시 일치). 끝까지 서 있음 | **틀림 — 비틀거림 동작이 들어 있음** |
| **Zombie Crawl** | 66 | 위와 같음. 골반 0.89~0.98m로 기지 않음 | **틀림 — 비틀거림 동작이 들어 있음** |

세 파일은 파일 해시만 다르고 동작은 같다. 좀비 쓰러짐과 좀비 기기는 받지 못한 것이다. 좀비 쓰러짐은 사람용 Dying Falling Backward로 대신했고, 좀비 기기는 넣지 않았다.

### 만든 방법

- `tools/blender/realpilot_characters.py --mixamo <폴더>`로 만든다. 몸에 MPFB의 `mixamo` 뼈대(mixamorig 뼈 52개, 손가락 포함)를 붙이고, 그 뼈대를 받은 동작의 T자 기본 자세와 같은 방향으로 맞춘 뒤 기본 자세로 굳혔다. 동작은 뼈마다 "기본 자세에서 얼마나 돌았는지"를 그대로 옮겼고 골반 이동은 다리 길이 비율로 줄였다(`tools/blender/realpilot_mixamo.py`). 11~12뼈 단순화는 쓰지 않았다. `--mixamo` 없이 돌리면 이전 시험판이 그대로 나온다.
- 무기는 오른손 손바닥에 둔 보조 뼈 `b_hand_r`(변형에 쓰지 않음)에 붙는다. 기존 무기 부착 코드는 그대로다. 손가락은 휘두르기 동작의 손 모양대로 손잡이를 감싼다.
- 게임 타이밍에 맞춘 것: 휘두르기는 73프레임 중 12~62프레임을 0.7초로 줄이고 접촉 순간(원본 28프레임)을 `swing_contact_sec`(0.333초)에 맞췄다. 좀비 할퀴기는 10~58프레임을 0.73초로, 좀비 맞기는 10~46프레임을 0.6초로 줄이고 뒤로 밀리는 이동은 12%만 남겼다(실제 밀림은 게임의 기존 연출이 한다). 엎드리기·기기는 몸이 땅에 묻혀서 골반을 4.5cm 올렸다.
- `lie`(쓰러진 자세)와 `prone`(엎드린 자세)은 지금 게임 방식대로 멈춘 자세 한 장이다. `lie`는 쓰러지는 동작의 마지막 프레임이다.

| | 뼈 | 클립 | GLB |
| --- | ---: | --- | ---: |
| `person.glb` | 53 (mixamorig 52 + `b_hand_r`) | idle, walk, run, swing, hit, die, lie, prone, crawl, crouch_walk, pickup | 3.8MB |
| `zombie.glb` | 52 | idle, walk, run, attack, hit, die, lie, bite | 4.1MB |

삼각형(14,599 / 14,600, 원거리 2,899)과 텍스처(1024² 두 장)는 그대로다.

### 게임 코드

`style_a_actor.gd`에 아래를 넣었다. 모두 모델에 해당 클립이 있을 때만 동작하므로 그림체 A 모델은 그대로다(테스트로 확인).

- 걷기·달리기·기기 클립을 실제 이동 속도에 맞춰 0.6~1.8배로 재생한다. 클립별 기준 속도는 Blender에서 "땅에 닿은 발이 뒤로 밀리는 속도"로 잰 값이다(`StyleAModels.PILOT_STRIDE_MPS`: 사람 걷기 0.93, 달리기 2.32, 기기 0.24, 좀비 걷기 0.40, 달리기 2.54 m/s).
- 시험판은 사람 1.6m/s, 좀비 1.3m/s 이상이면 달리기 클립을 쓴다. 그래서 추격하는 좀비(3.2m/s)가 달린다. 기존에는 좀비에게 달리기가 없었다.
- 맞아서 번쩍일 때 `hit` 클립을 한 번 재생한다. 휘두르는 중이거나 자세(눕기·엎드리기) 중이거나 쓰러지는 중이면 재생하지 않는다.
- 엎드린 채 움직이면 `crawl`, 멈추면 `prone`.
- 번쩍임·밀림·히트스톱·쓰러짐 코드는 손대지 않았다. 쓰러짐은 지금처럼 0.26초 동안 `lie` 자세로 넘어간다.

게임에 연결하지 않은 클립: `die`(쓰러지는 전체 동작 1.8초 — 게임의 쓰러짐 시간이 0.26초라서 쓸 자리가 없음), `crouch_walk`(게임에 웅크리기 자세가 없음), `pickup`(줍기 연출 이벤트가 없음), 좀비 `bite`. GLB에는 들어 있다.

### 화면

| 파일 | 내용 |
| --- | --- |
| [mixamo_walk_strip.png](../art/samples/realpilot/mixamo_walk_strip.png) | 사람·좀비 걷기 6프레임 |
| [mixamo_attack_strip.png](../art/samples/realpilot/mixamo_attack_strip.png) | 사람 휘두르기, 좀비 할퀴기 6프레임 |
| [mixamo_compare.png](../art/samples/realpilot/mixamo_compare.png) | 왼쪽 이전 11뼈 동작, 오른쪽 Mixamo. 위 걷기, 아래 공격. 클립의 같은 진행 비율 |
| [mixamo_run_strip.png](../art/samples/realpilot/mixamo_run_strip.png) | 사람·좀비 달리기 |
| [mixamo_fall_hit_strip.png](../art/samples/realpilot/mixamo_fall_hit_strip.png) | 사람 쓰러짐(`die`), 좀비 맞기 |
| [mixamo_crawl_bite_strip.png](../art/samples/realpilot/mixamo_crawl_bite_strip.png) | 사람 기기, 좀비 물어뜯기 |
| [realpilot_grip.png](../art/samples/realpilot/realpilot_grip.png), [mixamo_grip_zoom.png](../art/samples/realpilot/mixamo_grip_zoom.png) | 접촉 순간의 방망이·도끼, 손 확대 |
| [realpilot_game_attack_frames.png](../art/samples/realpilot/realpilot_game_attack_frames.png), [realpilot_game_attack.png](../art/samples/realpilot/realpilot_game_attack.png), [realpilot_game_prone.png](../art/samples/realpilot/realpilot_game_prone.png) | 실제 게임 창(로컬 서버 접속), 맨손 휘두르기와 엎드리기 |

`compare_lineup.png`, `realpilot_closeup.png`, `realpilot_street.png`, `style_a_street.png`도 새 모델로 다시 찍었다.

바로잡음: 이전 커밋의 `realpilot_street.png`·`style_a_street.png`는 걷는 자세로 찍었다고 적었지만 실제로는 선 자세였다(촬영 도구가 자세를 잡기 전에 캐릭터가 기본 서기를 재생함). 이전 GPU 측정의 좀비도 걷지 않고 서 있었다. 도구를 고쳤고 이번 화면과 측정은 실제로 걷는 상태다.

### 직접 열어 본 평가

나아진 점

- 움직임이 확실히 사람 같아졌다. 걷기에서 골반·어깨가 같이 돌고 무릎이 접히며 팔이 자연스럽게 흔들린다. 이전에는 다리와 팔이 막대처럼 앞뒤로만 갔다.
- 휘두르기에 몸 전체가 들어간다. 발을 벌리고 허리를 돌려 휘두른다. 손가락이 방망이 손잡이를 감싼다.
- 좀비가 좀비답다. 구부정하게 팔을 앞으로 뻗고 비틀거리며 걷고, 할퀴기와 맞고 휘청이는 동작이 따로 있다.
- 쓰러진 자세가 사람이 넘어진 모양이다(이전에는 선 자세를 통째로 눕힌 것).

어색한 점

- 발 미끄러짐이 남는다. 게임의 이동 속도가 동작보다 빠르다. 플레이어 걷기 4m/s는 달리기 클립을 1.72배로 돌려 맞추지만, 달리기 6m/s는 2.6배가 필요한데 1.8배에서 막아 두어 발이 미끄러진다. 좀비 배회 0.8m/s·수색 1.2m/s도 걷기 클립(0.40m/s)을 1.8배까지만 올리므로 미끄러진다. 고치려면 게임 속도를 낮추거나 더 빠른 동작을 받아야 한다. 띠 그림은 제자리 자세만 보여 주므로 미끄러짐은 그림으로 확인되지 않는다 — 속도 계산으로 판단한 것이다.
- 실제 게임 창에서 이동하는 장면은 이번에도 못 찍었다(촬영 도구가 키를 계속 누르지 못함). 속도 맞춤과 달리기 전환은 테스트로만 확인했다.
- 휘두르기 0.7초는 원본 1.7초를 2.4배로 줄인 것이라 되돌아오는 구간이 급하다. 무기 방향은 동작마다 손보지 않아서 접촉 순간 방망이가 아래쪽으로 기운다.
- 휘두를 때 재킷 어깨와 겨드랑이가 접히고 늘어난다. 옷이 몸에 붙은 한 겹 메시라서다.
- 쓰러짐은 0.26초에 자세가 바뀌는 지금 방식이라 1.8초짜리 넘어지는 동작은 게임에서 보이지 않는다. 쓰러진 몸은 선 자리에서 약 1m 뒤에 놓인다.
- 좀비 쓰러짐·기기 동작이 없다(받은 파일이 다른 동작). 좀비도 사람처럼 뒤로 넘어진다.
- 서 있을 때 좀비는 다리를 넓게 벌린 자세라 여러 마리가 모이면 똑같아 보인다.
- 얼굴, 머리카락, 집과의 어울림, 어두운 옷 문제는 그대로다.

### GPU 시간 (다시 잼)

같은 조건(RTX 2060, 1600×900, VSync 끔, 가까이 20 + 멀리 200, 모두 걷기 재생, 120프레임 뒤 240프레임), 세 번씩.

| 조건 | GPU 중앙값 | GPU 95백분위 | 드로 콜 |
| --- | ---: | ---: | ---: |
| 1단계(`style_a`) | 0.879 / 0.880 / 0.881ms | 0.890 / 0.890 / 0.891ms | 555 |
| 시험판 + Mixamo | 1.317 / 1.349 / 1.399ms | 1.945 / 2.023 / 2.055ms | 1,105 |

Mixamo 뼈대(52개)로 바꾼 뒤에도 GPU 중앙값은 11뼈 때(1.16~1.41ms)와 비슷하고 95백분위는 조금 올랐다. 프레임 전체 시간(`Performance.TIME_PROCESS`)은 두 조건 모두 12~14ms로 차이가 없었는데, 이 값은 다른 무언가에 묶여 있는 것으로 보여 CPU 쪽 애니메이션 비용은 이 측정으로 판단할 수 없다.

### 검사

- `tools/run_tests.sh --files=actor,visual,presentation,combat_feel,project_scripts_compile,test_tiers`: 13개 파일, 137개 통과, 실패 0. 새 테스트 하나(속도 맞춤, 달리기 전환, 맞기, 쓰러짐, 기기, 그림체 A는 그대로)와 고친 테스트 하나(mixamorig 뼈·손가락 뼈·새 클립 확인).
- 실제 게임 창: 로컬 서버 접속, 서버·클라이언트 종료 코드 0, 스크립트 오류 없음.

### 사용자가 정하거나 받아 주면 좋을 것

1. 좀비 쓰러짐과 좀비 기기를 다시 받기. Mixamo에서 `Zombie Dying`(또는 `Zombie Death`)과 `Zombie Crawl`을 각각 고른 뒤, 내려받기 전에 미리보기 화면에서 그 동작이 재생되는지 확인하고 받는다(이번에는 세 파일에 같은 동작이 들어갔다). 설정은 같다: FBX Binary, Without Skin, 30fps, keyframe reduction none, 기기는 In Place.
2. 바닥에서 줍는 동작이 필요하면 `Picking Up` 또는 `Pick Up Item`처럼 몸을 숙이는 것으로.
3. 발 미끄러짐을 줄이려면 게임 이동 속도(걷기 4m/s, 달리기 6m/s)를 낮출지, 아니면 더 빠른 달리기(`Fast Run`, `Sprint`)를 받을지.
4. 쓰러지는 전체 동작(`die`)과 줍기·웅크리기를 게임에 연결할지. 연결하려면 쓰러짐 시간 설정과 클라이언트 이벤트를 손봐야 한다.

## 좀비 쓰러짐·기기 다시 받음, 리타깃 확인 (2026-11-30 추가)

### 다시 받은 두 파일

사용자가 미리보기 제목("ZOMBIE DYING ON X BOT", "ZOMBIE CRAWL ON X BOT")을 확인하고 다시 받았다. Blender에서 열어 이전 파일과 다른지 먼저 쟀다.

| 파일 | 프레임 | 잰 결과 | 판정 |
| --- | ---: | --- | --- |
| Zombie Dying Forward (640,416바이트) | 101 | 골반 0.94→0.09m, 앞으로 1.22m, 척추가 100도까지 기움. 자세 해시가 비틀거림 파일과 다름 | 맞음 — 앞으로 쓰러짐 |
| Zombie Crawl (731,936바이트) | 155 | 골반 0.09~0.15m, 제자리. 자세 해시가 다름 | 맞음 — 기기 |

- 좀비 `die`: Zombie Dying Forward 1~81프레임(2.67초). 좀비 `lie`: 같은 동작의 마지막 프레임.
- 좀비 `crawl`: 새로 추가(5.1초 주기, 잰 기준 속도 0.16m/s). 게임에 좀비가 기는 상태가 없어서 연결하지는 않았다. GLB에만 들어 있다.
- 원본은 쓰러지며 앞으로 1.22m 나간다. 그대로 두면 시체가 서버 위치에서 1m 넘게 떨어져 놓이므로 이동을 절반만 남겼다.
- 사람의 쓰러짐은 그대로 Dying Falling Backward다.

### 좀비 걷기에서 팔이 얼굴을 가리는 문제 — 리타깃 오류가 아니다

원본 FBX의 관절 위치와 구운 결과를 같은 프레임에서 비교했다(`--check` 옵션, `realpilot_mixamo.check`).

- 숫자: 좀비 걷기 0·40·80프레임, 사람 휘두르기 4·10·14프레임에서 모든 뼈의 방향(자기 관절→자식 관절)을 원본과 비교했다. 가장 큰 차이가 0.005도 미만이다. 받은 파일들의 기본 자세도 서로 같다(뼈 방향 차이 0.0도).
- 그림: [mixamo_retarget_check.png](../art/samples/realpilot/mixamo_retarget_check.png). 주황색 막대가 원본 뼈대, 오른쪽이 시험판이다. 위 줄 사람 휘두르기, 아래 줄 좀비 걷기.
- 결론: 받은 `Zombie Walk.fbx` 자체가 두 팔을 어깨~머리 높이로 앞으로 뻗고 고개를 깊이 숙인 채 걷는 동작이다. 원본 막대에서도 팔이 머리 높이에 있다. 띠 그림은 앞 비스듬한 방향에서 찍어서 가까운 팔이 숙인 얼굴 앞을 지나가고, 시험판은 팔이 굵어서 더 가려 보인다. 팔을 늘어뜨리고 걷는 동작이 아니다.
- 사람 휘두르기에서 몸이 옆으로 꺾이는 것도 원본과 같다. 원본이 허리를 크게 돌리며 오른쪽에서 왼쪽으로 휘두르는 동작이고, 2.4배로 줄여서 더 급해 보인다.

리타깃은 고치지 않았다(고칠 오류가 없음). 팔을 내린 좀비 걷기를 원하면 다른 동작을 받거나(아래), 이 동작의 위팔을 일정 각도 내리는 보정을 넣을 수 있다. 보정은 원본과 달라지므로 사용자가 정하면 한다.

### 다시 찍은 화면

- [mixamo_walk_strip.png](../art/samples/realpilot/mixamo_walk_strip.png), [mixamo_compare.png](../art/samples/realpilot/mixamo_compare.png): 다시 찍었지만 사람·좀비 걷기와 공격 클립이 바뀌지 않아 이전과 같은 그림이다.
- [mixamo_fall_hit_strip.png](../art/samples/realpilot/mixamo_fall_hit_strip.png): 위 줄이 좀비 쓰러짐(새 동작), 아래 줄 좀비 맞기. 이전에는 위 줄이 사람 쓰러짐이었다.
- [mixamo_crawl_bite_strip.png](../art/samples/realpilot/mixamo_crawl_bite_strip.png): 위 줄이 좀비 기기(새 동작), 아래 줄 물어뜯기. 이전에는 위 줄이 사람 기기였다.

### 열어 본 평가

- 좀비 쓰러짐: 뒤로 젖혀졌다가 무릎을 꿇고 앞으로 엎어진다. 사람과 다른 넘어짐이라 구분된다. 다만 게임의 쓰러짐은 여전히 0.26초에 `lie` 자세로 바뀌므로 이 과정은 게임에서 보이지 않고 마지막 엎어진 자세만 쓰인다.
- 좀비 기기: 한 팔씩 뻗어 몸을 끄는 동작이 읽힌다. 다리는 바닥에 끌린다. 게임에 연결되지 않았다.
- 좀비 걷기의 얼굴 가림은 그대로다(위 설명).

### 검사

`tools/run_tests.sh --files=actor,visual,presentation,combat_feel,project_scripts_compile,test_tiers`: 13개 파일, 137개 통과, 실패 0. `person.glb`는 다시 만들어도 바이트가 같았고 `zombie.glb`만 바뀌었다(4.5MB). GPU 측정과 실제 게임 창 촬영은 이번에 다시 하지 않았다.

### 사용자가 정하거나 받아 주면 좋을 것

- 팔을 내리고 걷는 좀비를 원하면 Mixamo에서 다른 좀비 걷기를 미리보기로 골라 받는다. 검색어 "zombie walk"로 여러 개가 나오는데, 미리보기에서 팔이 허리 아래로 늘어진 것을 고른다(`Walking` 계열 중 좀비 태그, `Zombie Stumbling` 등). 설정은 같다(In Place 체크).
- 또는 지금 동작에서 위팔만 내리는 보정을 넣을지 정한다.
