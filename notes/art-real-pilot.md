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
