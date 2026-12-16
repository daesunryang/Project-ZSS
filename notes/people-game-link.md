# 게임 연결 1단계 — 외형 데이터

## 사용자 결정

- 2026-12-14 "외형이랑 외모도 다양하게, 그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야"
- 그때 고른 다양화 범위: "머리·수염·눈썹", "체형"(마름·보통·통통·근육형), "키 차이"(±5% 정도, 게임에서 크기 조절). NPC 도 같은 규칙.
- 2026-12-15 "게임 연결 계획 세워줘" → 계획 제시 → 사용자 "그렇게 해". 계획의 기본값(따로 말 없으면 따름):
  - 체형 6단계 → 셰이프 키(2단계에서 씀)
  - 키 ±5%
  - 머리 id 이전 bob→long, medium→parted, ponytail·bun→long, curly→afro, bald→buzz

## 작업 기록

- 2026-12-16 기준 5091c2f, people-game-link 확인. 이번 단계는 외형 데이터와 기존 Style A 호환, 검증·저장·전송 계약까지다. 새 모델 렌더링·미리보기·좀비 상속은 뒤 단계에서 다룬다.
- 2026-12-16 외형 13칸을 성별·나이, 체형·키, 피부색·얼굴형, 머리 모양·색, 눈썹·수염·안경, 옷 색 순으로 둔다. Style A GLB의 일반·원거리 머리 각 8종 확인. crop은 short, parted는 medium, afro는 curly를 쓰고 short·buzz·crop에 모자를 허용한다.
- 2026-12-16 검증·저장 단계. 성별과 수염 조합은 요청과 NPC 정의에서 거부하고 복구와 무작위 선택에서는 none으로 맞춘다. 저장 v5는 머리 ID만 변환하고 프로토콜은 29를 사용한다.
- 2026-12-16 NPC 단계. young_adult·adult는 young, middle_aged는 middle, elder는 old로 표시한다. 기존 나이 그룹·직업·체형·키는 유지하고 얼굴형·눈썹·수염·안경 조합으로 구분한다.
- 2026-12-16 회귀 검사 준비. 실제 13명 정의와 공개 행, 구 머리 6종 이전, 생성 거부·복구·재접속, Style A 거리별 머리와 모자, 프로토콜 숫자를 검사한다.
- 2026-12-16 문서·검사 단계. docs/09·10·14·15에 13칸과 beard_not_allowed, 플레이어 v5, 프로토콜 29, PL-001~005를 기록한다. 원본 assets 보호를 위해 .tmp_s1/test 복사본에서 순차 실행한다.

## 2026-12-16 NPC 외형 배정안

| 이름 | 직업 | 성별 | 나이 | 얼굴형 | 머리 | 눈썹 | 수염 | 안경 |
|---|---|---|---|---|---|---|---|---|
| 최봉수 | animal_care | male | old | square | short | thick | full | none |
| 류도현 | maintenance | male | young | long | short | natural | stubble | none |
| 이하은 | research | female | young | round | long | fine | none | glasses |
| 민지호 | gathering | male | young | base | parted | natural | none | none |
| 강말순 | cooking | female | old | round | long | arched | none | glasses |
| 한서윤 | medical | female | young | long | long | base | none | none |
| 배수아 | farming | female | young | base | long | natural | none | none |
| 오태식 | construction | male | middle | square | buzz | thick | mustache | none |
| 정우진 | guard | male | young | base | short | thick | none | none |
| 김영호 | cleaning | male | middle | round | buzz | base | goatee | glasses |
| 최영락 | farming | male | young | round | parted | natural | none | glasses |
| 장도훈 | maintenance | male | young | square | short | base | stubble | none |
| 박서준 | gathering | male | young | long | afro | arched | none | none |

## 검사 기록

- 2026-12-16 첫 character 137 통과·1 실패. 키의 두 번째 배율이 연속 치환으로 세 번째와 거의 같아진 것을 등간격 검사로 발견했다. short를 0.966666667로 고치고 7개 값을 대조했다. 다음 치환은 값 전체를 기준으로 한다. 인증서 저장소 오류와 테스트 결과는 분리해 기록한다.
- 2026-12-16 character 재검사 138 통과·0 실패. 생성·거부·ENet 복제·재접속·저장 복구·Style A 두 거리의 머리와 모자까지 확인했다. 루트 인증서 저장소 접근 실패로 스크립트 종료 코드는 1이다.
- 2026-12-16 최종 Godot 4.7.2 필터별 통과 수는 character 138, appearance 8, npc_state 11, npc_net 18, save 155, migration 3, presentation 109, protocol 5(중복 제외 396건). 추가 rpc_table 6, default_settings 19까지 총 472회, 중복 제외 416건 통과·0 실패. 숫자 29를 확인하는 13개 테스트 모두 실행. 모든 실행에서 Failed to read the root certificate store. 때문에 run_tests.sh 종료 1, 다른 엔진 오류·resources still in use 없음. 전체 check.sh 및 실제 화면은 미확인.
- 2026-12-16 3단계에서는 여성 선택 시 수염을 none으로 바꾸고 줄을 숨기며 beard_not_allowed 전용 안내 문구도 확인한다. 좀비 전송 변경 시 이미 사용한 29 다음 번호를 검토한다.
- 2026-12-16 샌드박스가 임시 복사본 삭제 승인 요청을 거절해 .tmp_s1/ 안에만 .gitignore를 두었다. 검사 로그와 복사본은 커밋에서 제외한다.

## 게임 연결 2단계 — 실사 플레이어·NPC

- 2026-12-16 기준 52a23ba 확인. 사용자 “실사 모드에서만 (추천) — realpilot 설정일 때만 새 모델을 씁니다. 기본 Style A는 그대로라 그림 승인 전에 게임 기본 모습이 바뀌지 않습니다.” 원래 assets 변경 709건을 보존하고 .tmp_s2/test에서만 import·검사한다.
- 2026-12-16 순수 계산 단계. GLB의 64개 메시·재질 9개·키 8개를 확인했다. 내보내기 설정에서 커버 JSON이 빠질 수 있어 동일한 남녀 공통 표를 코드에 두고 원본 14행과 검사한다.
- 2026-12-16 연결 단계. 루트가 제자리인 이동 클립은 골반부터 발까지 변환을 합성해 접지 속도를 구한다. 다시 선택한 부품만 새 GLB 인스턴스에서 가져와 원래 뼈대에 붙이고 나머지는 해제한다.
- 2026-12-16 검사 단계. 첫 realpilot_motion 실행이 parts_for의 PackedStringArray.erase에서 signal 11로 중단됐다. 몸 영역은 덮개 합집합으로, 필요한 부품 목록은 find와 remove_at으로 바꿔 재검사한다.
- 2026-12-16 재검사. 삭제를 없애도 덮개 반복 중 같은 종료가 재현됐다. COVERS의 값 선언을 실제 리터럴과 같은 Array로 맞춘 뒤 realpilot 3건 통과, 스크립트는 인증서 오류로 종료 1. 다음은 외형 교체·NPC·50명 측정이다.
- 2026-12-16 회귀 단계. 첫 신규 6건 중 2건은 String과 StringName 비교로 실패했고 부품 교체 때 재질 해제 오류와 owner 경고도 확인했다. 클립 상수 비교, 교체 전 재질 해제와 owner 분리 후 presentation 115건 통과. 인증서 오류는 별도다. 실제 ClientView에서 사망 뒤 다른 성별로 재생성하는 검사를 추가한다.
- 2026-12-16 캡처·문서 단계. 접속 위치나 NPC 이동에 의존하지 않도록 capture_view.gd의 PNG 저장을 쓰는 고정 배치 검사 장면에 플레이어 1명과 실제 NPC 정의 3명을 놓는다. 서버와 연결한 재생성은 별도 통합 검사에서 확인한다.

### 2026-12-16 보폭과 부품

- `tools/blender/realpilot_people.py`는 보폭을 출력하지만 이 GLB의 빌드 수치 기록은 저장소에서 찾지 못했다. `notes/art-real-pilot.md`의 0.93/2.32/0.24는 이전 모델 값이다. 새 GLB에서 walk/run/crawl의 골반 Z 시작·끝 차이는 각각 0.018/0.00004/0.00007mm로 거의 제자리다. 클립 길이로 나누면 실제 보폭을 얻을 수 없다.
- `realpilot_mixamo.py`의 접지 기준을 가져와 30Hz GLB 키마다 루트와 골반부터 좌우 Foot까지 부모 변환을 곱했다. 각 발의 최저 Y + 0.03m 이하에 연속 두 키가 있을 때 월드 Z 차의 절댓값을 키 시간 차로 나눈 뒤 양발을 합쳐 평균했다. walk 45구간 0.91917, run 11구간 2.31919, crawl 85구간 0.22293m/s. 코드에는 소수 둘째 자리까지 쓴다. 이동 규칙은 그대로이며 실제 발 미끄러짐은 미확인이다.
- 옷·체형·재질 대응은 docs/15 §40 PL-006~010에 기록했다. 수염 네 부품의 재질은 모두 brow다. 새 모델은 별도 lod_body와 prone_feet가 없다. 기존 실사 사람의 두 거리 예산 검사는 원본 person.glb를 직접 불러와 유지한다.
- 3단계에서는 같은 actor에 apply_appearance를 다시 호출할 수 있다. 해제된 부품 참조는 보관하지 말고, 여성 선택 시 수염을 none으로 바꾼다. 4단계에서는 원래 옷과 얼굴을 유지하려면 좀비 ID로 옷을 다시 추첨하지 않도록 한다. 현재 사람용 동작과 별개로 zombie_* 클립·감염 재질·전송 범위와 거리별 비용을 확인한다.

### 2026-12-16 조정자용 화면 확인

Git Bash에서 Godot 4.7.2로 import가 끝난 검사 복사본을 쓴다. 아래 명령은 이 작업 폴더에서 실행한다. 다른 검사 복사본을 쓰면 `--path`를 바꾼다. `tests/capture_modular_people.gd`는 `tools/capture_view.gd`의 PNG 저장 기능을 상속하고 이 프로세스에서만 realpilot을 선택한다. 서버 접속 없이 왼쪽부터 노년 플레이어, 한서윤, 강말순, 류도현을 고정 배치한다. 실제 접속 화면과 프레임 성능은 따로 확인한다.

```bash
export GODOT='D:/LAST-HAVEN/godot/Godot_v4.7.2-stable_win64.exe'
export ZSS_CAPTURE_PATH="$(pwd -W)/.tmp_s2/people-$(date +%s).png"
"$GODOT" --path .tmp_s2/test --windowed --resolution 1600x900 --script res://tests/capture_modular_people.gd
```

- 1600×900 헤드리스 뷰포트 투영에서 배우 4명의 발 위치와 높이 2m 지점이 화면 안에 들어옴을 확인했다. 실제 창의 PNG, 머리카락 알파, 손과 물체 위치, 피부 경계, 움직일 때의 옷 겹침과 FPS는 미확인이다.

### 2026-12-16 2단계 최종 검사

- Godot 4.7.2 Stable, `.tmp_s2/test`에서 `bash tools/run_tests.sh`를 순차 실행했다. `--filter=presentation` 116건, `--filter=character` 146건, `--filter=npc_visual --files=modular_character_presentation,npc_net_state,npc_dialogue_net_state` 1건, `--filter=client_view --files=client_presentation,character_creation_screen` 3건, `--files=modular_character_presentation,npc_net_state,npc_dialogue_net_state,test_tiers,project_scripts_compile,combat_feel_test` 53건. 합계 319회, 파일·메서드 이름 중복 제외 272건 통과, 실패 0건이다.
- 다섯 실행 모두 `ERROR: Failed to read the root certificate store.` 때문에 스크립트 종료 1이다. 다른 엔진 오류·경고와 resources still in use는 없었다. 전체 check.sh는 미실행이다. 작업 폴더 밖에서 쓰기가 필요한 검사는 조정자가 확인한다.
- 실제 GLB에서 11개 클립, 오른손 b_hand_r 부착, 엎드림↔기기, 피격 중 성별 교체, 머리 키 초기화, 사망·투명도 복원, 간호사 직업 옷, 사망 NPC 눕기, 서버 접속 후 사망과 다른 얼굴로 재생성을 확인했다. 원본 64개 중 노년 남성 경비복 사례는 55개가 즉시 해제되고 9개가 남았다.
- `test_realpilot_character_batch_cost`에서 시드 52로 외형 50개를 미리 뽑고 GLB를 캐시한 뒤 생성·트리 추가·첫 외형 적용을 쟀다. 최종 세 실행에서 116.266, 117.787, 113.559ms(중앙값 116.266ms). 로딩·개수 집계·마지막 해제는 제외했다. 메시 8개 16명, 9개 18명, 10개 13명, 11개 3명. 머리에 눈 표면이 하나 더 있어 50명 합계 453메시·503표면, 1명 평균 9.06메시·10.06표면이다. 화면 FPS와는 별개다.
- 원본과 검사 복사본의 수정·추가 코드 및 테스트 12개가 해시로 일치했다. 원본 assets의 기존 변경 목록 709건 동일. 조정자가 쓸 복사본과 로그는 `.tmp_s2/`에만 남긴다.

## 게임 연결 3단계 — 생성 화면의 외형과 3D 미리보기

- 2026-12-16 기준 734b84e 확인. 2026-12-15 사용자 선택 “넣기 (추천)”, 계획 승인 “그렇게 해”. 새 6칸과 선택지의 한국어 이름은 이미 있다. 기존 assets 변경 709건을 보존하고 `.tmp_s3/test`에서만 검사한다.
- 2026-12-16 모델 단계. select와 cycle은 여성 수염을 none으로 정리하며 남성 복귀 시에도 유지한다. 무작위는 카탈로그를 그대로 쓴다. 생성 화면에서만 beard_not_allowed를 한국어로 안내한다.
- 2026-12-16 미리보기 단계. 왼쪽에 독립 월드와 player_preview 한 명을 두고 여는 동안만 유지한다. 외형 줄은 따로 스크롤하고 회전은 버튼당 30도, 드래그 가로 1px당 0.01rad로 둔다.
- 2026-12-16 검사 준비. 모델은 4개 시드 128회와 직접 선택·양방향 순환, 화면은 6칸과 요청·거절, 두 모델의 대기 동작·부품·해제·재열기를 검사한다.
- 2026-12-16 기존 생성 화면 10건 통과. 확장 검사 첫 실행은 48건 통과·1건 실패. 두 모델의 idle 값을 String과 StringName으로 비교해 실패한 단언을 StyleAActor.IDLE로 고쳤다. 1280×720 패널·카메라 투영과 드래그 입력은 통과했다. 두 실행 모두 인증서 저장소 오류가 있었다.
- 2026-12-16 캡처 단계. 조정자가 아래 명령으로 realpilot 여성 정면, 남성 정면, 같은 남성 오른쪽 60도를 차례로 저장한다. 그림과 조명 검토는 실제 PNG에서 한다.
- 2026-12-16 문서 단계. docs/09 §14.24, docs/11 §2.8·4·16, docs/15 P2-179·§40 PL-011~012를 갱신했다. 재검사에서 character 152건과 client_view 3건이 모두 통과했고 두 번 다 인증서 오류로 종료 1이다.

### 2026-12-16 조정자용 생성 화면 캡처

Windows Git Bash에서 이 작업 폴더의 import가 끝난 검사 복사본을 사용한다. 기존 파일이 있으면 덮어쓰지 않는다. 출력은 `.tmp_s3/creation-<시각>-{female,male,rotated}.png` 세 장이다.

```bash
export GODOT='D:/LAST-HAVEN/godot/Godot_v4.7.2-stable_win64.exe'
export ZSS_CAPTURE_PATH="$(pwd -W)/.tmp_s3/creation-$(date +%s).png"
"$GODOT" --path .tmp_s3/test --windowed --resolution 1600x900 --script res://tests/capture_character_creation.gd
```

### 2026-12-16 3단계 최종 검사

- Godot 4.7.2 Stable로 `.tmp_s3/test`에서 `bash tools/run_tests.sh`를 한 번에 하나씩 실행했다. `--filter=character` 152건, `--filter=client_view` 3건, `--filter=presentation` 118건, `--files=trait_view,project_scripts_compile,test_tiers` 9건 통과. 총 282회, 파일명·메서드 기준 중복 제외 242건 통과, 실패 0건이다.
- 네 실행 모두 `ERROR: Failed to read the root certificate store.` 때문에 종료 1이다. 다른 엔진 오류·경고 및 `resources still in use`는 없었다. 로그는 `.tmp_s3/{character,client_view,presentation,extra}.log`에 있다. 전체 check.sh, 실제 창 PNG와 시각 품질은 미확인이다.
- 변경·추가한 코드와 씬·테스트·문서 12개는 검사 복사본과 해시가 일치했다. 원본 assets의 기존 변경 목록 709건도 같다. docs/09는 저장소에 CRLF로 들어 있어 일반 `git diff --check`가 추가한 세 줄의 CR을 지적한다. 원래 줄바꿈을 유지했고 `git -c core.whitespace=cr-at-eol diff --check -- scripts scenes tests docs notes`는 통과했다.
- 4단계에서는 사망한 세대의 외형 13칸과 원래 옷을 결정한 ID·NPC 직업을 보존해야 한다. 미리보기 ID와 새 좀비 ID로 옷을 다시 고르지 않는다. 공개 정보 및 전송 변경 여부를 따로 검토한다.

### 2026-12-16 조정자 확인 (2·3단계)

- 2단계: 조정자가 check.sh 1965/0 통과, 실제 창 캡처(노년 플레이어와 NPC 3명)를 확인하고 734b84e 로 커밋했다. 캡처에서 회색 머리 노인의 눈썹이 거의 안 보이고 수염이 머리보다 진했다. 그림 판단은 사용자에게 넘겼다.
- 3단계: 거절 문구 "여성 캐릭터는 수염을 선택할 수 없습니다."를 화면 코드에서 ClientPresentationFormatter.format_creation_reason 으로 옮겼다(다른 거절 문구와 같은 자리). check.sh 1971/0 통과. 실제 창 캡처 3장(여성·남성·회전)에서 여성일 때 수염 줄이 숨고 미리보기 외형이 바뀌며 회전 버튼이 동작함을 확인했다.

## 게임 연결 4a단계 — 좀비 외모 데이터와 전송

- 2026-12-16 기준 583d660. 사용자 “그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야”, “알아봐도 된다”, “텍스처만”, NPC도 “같은 규칙”. “외모는 보인다, 이름은 숨긴다”. 원본 assets 709건과 art 2건을 보존하고 .tmp_s4a/test에서 검사한다.
- 2026-12-16 옷 단계. 사람의 기존 SHA-256 앞 8자리와 직업·태그 우선순위를 PersonOutfit으로 옮긴다. 일반 좀비만 별도 appearance 시드와 좀비 ID로 옷을 고른다.
- 2026-12-16 사망·저장 단계. 사망 순간에 외형을 복사하고 ID 대신 고른 옷 네 칸을 둔다. 월드·셀 모두 ZombieState를 통하므로 스키마 1의 선택 필드로 복원한다.
- 2026-12-16 전송 단계. 6칸 행·도메인 이벤트는 유지하고 ZombieNetModule이 신뢰 이벤트와 join의 looks에만 외모를 싣는다. 클라이언트도 미러와 나란히 ID별로 보관하며 이탈·제거·재접속 때 지운다.
- 2026-12-16 검사 단계. 실제 사망·셀 복구와 별도 ENet 관심 영역 이동을 검사하고 기존 생성 이벤트 키 단언에 look 한 칸과 개인정보 문자열 검사를 추가한다.
- 2026-12-16 문서 단계. 관심 영역·사망·컴파일 등 65건과 zombie_look 7건 통과, 인증서 저장소 오류로 각각 종료 1. 기본 외형 표본의 var_to_bytes는 look 604B, zombie_entered 900B, 기존과 동일한 행 88B다. ADR-009, §14.12·§14.20·§17.12, P2-134와 PL-013~015에 반영한다.
- 2026-12-16 경계 검사 보강. 같은 틱에 대기한 사망 요청, 노년·afro 외형, 월드 문서와 셀 문서 각각의 복구, 잘못된 join 외모 옆 정상 항목을 추가로 확인한다. 4b는 zombie_added에서 새 옷을 고르지 말고 changed 이후 모듈의 client_look을 읽는다.
- 2026-12-16 중간 회귀 검사. zombie 180건, save 156건, migration 3건 모두 통과했다. 필터에 해당하는 메서드를 소스에서 찾아 목록과 대조했다. 세 실행 모두 루트 인증서 오류로 종료 1이다.
- 2026-12-16 일반 좀비는 2026-12-15 사용자 선택 “무작위 사람 외형 (추천) — 좀비 id로 정해지는 무작위 얼굴·체형·옷에 좀비 텍스처를 씌웁니다.”, 계획 승인 “그렇게 해”. 그림은 4b에 남긴다.
- 2026-12-16 최종 검사. Godot 4.7.2 Stable로 .tmp_s4a/test에서 run_tests.sh를 순차 실행했다. zombie 180, save 156, migration 3, npc_health 35, protocol 7, character 152, presentation 118, client_view 3, realpilot 18, style_a 22건 통과. 필터와 일치하는 파일·메서드 전부를 대조했다. 별도 zombie_scope 8, extra 65, zombie_look 7, 최종 보강 검사 25건 포함 총 799회, 중복 제외 614건 통과·0건 실패다.
- 2026-12-16 14회 모두 Failed to read the root certificate store. 오류로 스크립트 종료 1. 다른 엔진 오류·경고와 resources still in use 없음. 검사한 scripts·tests 변경 및 추가 19개 파일 해시 일치, assets·art 기존 변경 목록 동일. 전체 check.sh·별도 프로세스 스모크·실제 화면은 미확인. 로그는 .tmp_s4a/*.log에 있다.
- 2026-12-16 조정자 4a 확인: 코드 검토(클라이언트 미러가 좀비를 먼저 넣은 뒤 event_received 로 look 을 보관하는 순서, 생성 이벤트·join·재진입 경로의 통합 테스트) 후 check.sh 1979/0 통과. 위험: look 하나 604B, look 을 실은 zombie_entered 900B 라서 많은 좀비가 한꺼번에 시야에 들어오면 신뢰 채널로 수십 KB가 간다. 대규모 좀비 측정 때 실제 전송량을 보고, 필요하면 옵션 순번(정수)으로 줄인다.

## 게임 연결 4b단계 — 실사 좀비 표시

- 2026-12-16 b0da808 확인. 사용자 “그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야”, “텍스처만”, “중간 (추천)”, “3가지 (추천)”, “실사 모드에서만 (추천)”. 기존 변경을 보존하고 .tmp_s4b/test 복사본에서 검사한다.
- 2026-12-16 보폭·import 단계. .tmp_s4b/stride.cjs로 GLB 30Hz 키에서 루트·골반부터 양 Foot까지 부모 변환을 합성했다. 각 발의 최저 Y + 0.03m 이하인 연속 두 키의 |ΔZ|/Δt 양발 평균은 zombie_walk 207구간 0.39062, zombie_run 16구간 2.36570, zombie_crawl 245구간 0.16022m/s. 사람 0.91917/2.31919/0.22293 재현. 사람 원본 .import는 밉맵만 켜져 있어 좀비 16장에는 지시대로 VRAM, 피부 노멀 3장에는 normal_map=1도 지정한다.
- 2026-12-16 외모·동작 단계. 10e 무늬는 wound 시드로 고르고 피부·상의·하의·신발에 적용한다. 기존 zombie_attacked의 wound_type으로 물기를 구분한다. 구형 실사 좀비의 두 거리 예산 검사는 사람과 같이 원본 GLB를 직접 읽어 유지한다.
- 2026-12-16 클라이언트 단계. added에서는 같은 묶음의 피격·공격을 받을 뼈대만 준비하고 changed에서 client_look을 읽는다. 사망 시 기존 연출 시계가 첫 구간을 진행하고 이후 zombie_die 끝에서 zombie_lie로 바꾼다. 16장 모두 Godot 4.7.2의 s3tc 출력과 UID를 확인했다.
- 2026-12-16 검사 단계. realpilot_motion 변경 전 1건과 변경 후 1건 통과(인증서 오류 종료 1). 같은 외모의 부품·키, 피부·눈·옷 재질, 늦은 진입·제거와 사망, 9클립, 50명 비용을 실제 GLB로 검사한다.
- 2026-12-16 캡처 단계. 신규 5건 통과·인증서 오류 종료 1. 요청의 “세 쌍”과 “일반 좀비 2명도 함께”에 맞춰 플레이어 1쌍·NPC 2쌍·일반 2명, 총 8명으로 배치한다. 각 쌍은 무늬 a/b/c 순이다.
- 2026-12-16 문서·회귀 단계. 단독 zombie_batch_cost 1건 통과, 인증서 오류 종료 1. GLB 로드 후 일반 좀비 sample_0~49 생성·트리 추가·외형 추첨·텍스처 적용 첫 140.714ms, 같은 ID 재생성 83.904ms. 7메시 2명·8메시 9명·9메시 27명·10메시 10명·11메시 2명, 합계 451메시·501표면(평균 9.02·10.02), 서로 다른 override 102개가 두 회 동일 객체. 집계와 해제는 시간에서 제외했다. docs/11·15·17 갱신과 필터 검사를 진행한다.

### 2026-12-16 조정자용 실사 좀비 비교 캡처

이 작업 폴더에서 Windows Git Bash로 실행한다. Godot 4.7.2로 import한 `.tmp_s4b/test`를 쓴다. 정지와 긁힘 접촉 자세가 각각 `-idle.png`, `-attack.png`로 저장된다. 기존 파일은 덮어쓰지 않는다.

```bash
export GODOT='D:/LAST-HAVEN/godot/Godot_v4.7.2-stable_win64.exe'
export ZSS_CAPTURE_PATH="$(pwd -W)/.tmp_s4b/zombies-$(date +%s).png"
"$GODOT" --path .tmp_s4b/test --windowed --resolution 1920x1080 --script res://tests/capture_modular_zombies.gd
```

왼쪽부터 노년 플레이어, 한서윤, 류도현을 각자 생전 모습과 좀비 순으로 놓고 오른쪽 두 명은 일반 좀비다. 1920×1080 헤드리스 투영에서 8명 각각 중심 좌우 0.45m·높이 0~2m, 3쌍의 같은 부품·키·크기, 좀비 5명의 공격 11/30초 정지를 확인했다. 실제 PNG와 미술 품질은 미확인이다. 긁힘은 명중 즉시 접촉 키로 가므로 앞 동작을 건너뛴다. 물기는 별도 접촉 키 정보가 없어 클립 처음부터 시작한다.

- 2026-12-16 기준 높이는 화면에서 각각 플레이어 1.80m, NPC 1.65m, 좀비 1.70m다. 모두 같은 키 배율을 쓴다. 4a에 생전 역할이 없어서 좀비는 기존 기준을 유지한다. 비교 캡처에서만 기준 1.75m를 공통으로 쓴다. 5단계 문서 정리 때 이전 좀비 모델·외형 설명과 ADR-009를 대조하고 6단계에서 실제 사망→좀비 키 차이와 옷, 무늬·눈, 배회 미끄러짐(0.39×1.8 < 0.8), 기울기, 쓰러짐→눕기, 다수 진입과 FPS를 확인한다.

### 2026-12-16 4b 최종 검사

- Godot 4.7.2 Stable, .tmp_s4b/test에서 bash tools/run_tests.sh를 순차 실행했다. 필터별로 일치하는 소스 파일을 --files로 좁히고 실제 통과 목록과 파일·메서드를 대조했다. presentation 125, zombie 187, client_view 4, realpilot 23, style_a 23건(362회, 중복 제외 319건) 전부 통과. 별도 project_scripts_compile·test_tiers·combat_feel_test 15건을 더해 377회, 중복 제외 334건 통과·실패 0건이다. 신규 7건과 50명 측정은 중복 합산하지 않았다.
- 각 실행은 Failed to read the root certificate store. 오류로 스크립트 종료 1이다. 다른 엔진 오류·경고·resources still in use 없음. 로그는 .tmp_s4b/*.log, 대조는 .tmp_s4b/report.cjs다. 코드·테스트·UID·설정·좀비 import 28개 해시 일치. 기존 assets·art 변경 경로는 동일하다. 전체 check.sh, 실제 창과 FPS, 실제 화면의 사망→좀비 전환은 미확인이다.
- 2026-12-16 조정자 4b 확인: check.sh 1986/0 통과. 실제 창 캡처 2장(정지·긁힘 접촉)에서 세 쌍의 얼굴·머리·옷이 같고 좀비 피부·피·눈이 적용됨을 확인했다. 산 사람의 검은 신발이 좀비에서 갈색으로 보인다. 코드 문제가 아니라 좀비 신발 덧칠 텍스처(무늬 a 알파 평균 0.19)가 신발 면 대부분을 흙빛으로 덮기 때문이다. 그림 판단은 사용자에게 넘겼다.

### 2026-12-16 4c 그림 수정 3건

사용자 지시: "1,2,3 다 고쳐줘" (1 좀비 신발 갈색, 2 노인 눈썹·수염 색, 3 좀비가 되면 키가 1.70m로 바뀜).

- 1 신발: 좀비 신발 덧칠 PNG 3장(무늬 a·b·c)의 알파를 `magick 원본 -channel A -evaluate multiply 0.4 +channel PNG32:결과`로 0.4배(평균 0.19 → 0.074). 원본은 zss-checks/people_fix123/shoes_orig에 보관. 원본 생성 스크립트는 저장소에 없어 PNG를 직접 고쳤다.
- 2 눈썹: 빨간색 진단 캡처로 눈썹 부품이 노화 머리에 묻히지 않음을 확인했다. 원인은 얇은 털이 밉맵에서 알파 0.5 아래로 떨어져 잘리는 것과 밝은 머리색. 눈썹만 잘라내기 기준 0.3, 색은 머리 휘도 × 0.45만큼 어둡게. 0.15는 너무 굵어 0.3을 골랐다.
- 2 수염: 수염 메시가 눈썹 재질을 같이 써서 따로 키 `beard`로 나눠 hair_color를 25% 밝게 한다. 턱 아래 그늘 때문에 같은 색이면 머리보다 진해 보였다.
- 3 키: 좀비 외형에 선택 키 `origin`(player·npc)을 더했다. 클라이언트가 플레이어 1.80m·NPC 1.65m·일반 1.70m 기준을 고른다. 2키 옛 데이터도 유효하다. 이 표시로 "원래 플레이어였다"는 것은 알 수 있으나 이름·ID는 여전히 없다. look 크기는 약 20바이트 늘어난다(미측정).
- 확인: 부분 테스트 zombie_look 7/0, modular_character_presentation 7/0, modular_zombie_presentation 7/0. 캡처 zss-checks/people_fix123/(people_lineup.png, zombies-idle-idle.png, feet_cmp.png, cut_cmp.png).
