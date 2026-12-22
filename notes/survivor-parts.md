# 2026-12-16 생존자 2단계 부품 교체와 외형 조절

- 사용자 결정은 “이대로 확정하고 2단계 진행해”다. 1단계 남녀 생존자의 얼굴·기본 복장·동작을 기준으로 삼는다. 2단계 시안의 미술 승인은 별개다.
- survivor-parts 작업 폴더를 main에서 만든 뒤 people-game-link의 cf93069까지 fast-forward했다. 별도 survivor-rig 작업 폴더의 1단계 파일을 복사했다. 원래 작업 폴더의 파일을 수정하지 않았다.
- 1단계의 Tripo 생존자 두 명과 기존 person_modular의 옷·인체·긴 머리를 사용했다. 별도 Tripo 생성은 하지 않았다. 새 모델은 assets/models/realpilot/survivor_parts에 있다. 남성 40개, 여성 37개 메시가 각각 53개 관절과 동작 20개를 공유한다. GLB는 교체 후보를 모두 포함하므로 Godot 검토 창에서 부품을 선택한다.
- scripts/presentation/survivor_parts.gd와 survivor_detail.gdshader에서 외형을 처리한다. 26개 수치와 17개 선택 항목이 있다. 여성은 수염과 수염 색을 숨긴다. 시안에서만 기본 크기는 남성 1.80m, 여성 1.68m로 두고 각각 ±5%를 조절한다. 게임 규칙과 서버 판정에는 영향이 없다.
- 재킷에는 기존 이너가 붙어 있다. 티셔츠·후드·운동용 이너 중 하나를 고르면 재킷을 벗는다. 하의도 운동복이 최소 착의다. 옷에 가리는 피부 부위는 숨긴다. 마스크를 벗으면 선택해 둔 수염이 다시 보인다. 원본 눈썹은 얼굴에 그려져 있어 색 변경 시 일자 눈썹을 위에 겹친다. 짧은 머리는 원본의 볼륨과 묶은 부분을 줄인다.
- 외형을 바꿀 때 동작을 재시작하지 않는다. 남녀 사이를 오가면 수정값은 창을 닫을 때까지 유지된다. 숫자 버튼은 한 값만, 외형 초기화는 현재 인물 전체를 되돌린다. F 또는 휠은 얼굴 확대, 좌우 화살표와 드래그는 회전, 숫자 1~4는 대기·걷기·달리기·웅크린 이동, Space는 멈춤과 재생, Esc는 종료다.

## 재현

저장소 루트에서 Blender 5.3 백그라운드와 Godot 4.7.2 Stable을 사용한다. 1단계 GLB와 추출된 색상 이미지가 필요하다.

```bash
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_survivor_parts.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/verify_survivor_parts.py
bash tools/run_tests.sh --files=survivor_parts_test,survivor_rig_test,modular_character_presentation_test,modular_zombie_presentation_test,test_tiers_test,project_scripts_compile,character_creation,style_a_actor,zombie_look_test
"$GODOT" --path . --windowed --resolution 1600x900 --script res://tests/capture_survivor_parts.gd
```

검토 창은 ZSS_PARTS_CONFIG에 JSON으로 sex, clip, tab, face, angle, values를 받는다. ZSS_CAPTURE_PATH를 새 PNG 경로로 지정하면 멈춘 자세로 촬영하고 종료한다. build/parts 아래에는 별도 검사 사본, 촬영본, 영상과 로컬 실행 바로가기가 있다.

## 검증과 남은 한계

- build/parts/test 사본에서 관련 9개 파일 71건이 통과했고 실패 0건이다. 첫 실행의 1건 실패는 걷기 이름을 String과 StringName으로 비교한 테스트를 고쳐 해결했다. 최종 로그에 자원 해제 경고와 스크립트 오류가 없다. 새 테스트 4건은 관절과 재질, 남녀 합계 48개 의상 조합과 동작 유지, 극단값과 초기화, 마스크와 염색의 독립성을 확인한다. 바로가기로 기본 화면 자동 촬영과 종료 코드 0을 확인했다.

- glTF Validator에서 각 GLB 오류와 경고 0건이다. 셰이더나 가져오기용 UV 등 미사용으로 표시되는 정보 항목은 남성 21건, 여성 18건이다. Godot이 모프 메시의 정점 색상을 자동으로 켜지 않아 눈이 하얗게 나온 문제를 인스턴스별 재질로 고치고 회귀 검사에 넣었다.
- 남성 운동화가 웅크린 이동에서 최대 41.35mm 떠서 확정본과 밑창과 발목 경계를 공유하도록 고쳤다. Blender에서 남녀 각각 397개 키, 신발 2종, 체형 최소·기본·최대의 총 4,764개 표본을 비교했다. 크기 조절 전 대기·걷기·웅크린 이동의 최저점은 키마다 1mm다. 달리기는 두 신발 모두 최고 약 58.3mm까지 뜬다. 모든 중간 프레임과 실제 맵의 보폭, 도구를 쥔 손의 접촉은 미확인이다.
- 최종 Godot 창에서 1600×900 비교 화면 28장, 1280×720 조작 검사 19개, 16초 영상 480프레임을 확인했다. 조작 검사는 코드로 실제 위젯 신호와 값을 바꾸어 수행했다. 영상은 30fps 고정 스텝으로 촬영했으므로 성능 측정에 쓸 수 없다.
- 기본값과 복합 극단값을 비교했다. 확대하면 짧은 머리의 목 뒷부분과 옷 이음새가 보인다. 일부 각도에서 긴 머리와 옷·가방, 가방끈과 상의가 겹친다. 교체용 옷의 디테일은 원본보다 단순하다. 모든 조합의 무관통을 보장하지 않는다.
- 전체 tools/check.sh, 게임 생성 화면에서의 입장, 저장·재접속, NPC와 사망 후 외형, 군중 성능은 미확인이다. 기본 게임과 서버의 동작은 바꾸지 않았다. 다음 단계는 외형 검토 후 생성 화면과 서버의 외형 데이터 연결이다.

## 2026-12-16 대기 자세 보정

- 사용자 요청은 “서있는 행동이 아직 어색해, 그리고 개선 좀 더 해”, 선택은 “정면을 보고 차분히 서서 호흡만 작게”다. 원래 약 9.93초인 동작에 작은 호흡 두 번을 넣었다. 고개와 발은 고정하고 양발의 벌어진 각도를 줄였다. 어깨를 내리고 손바닥을 몸 쪽으로 돌렸다.
- tools/blender/survivor_idle.py와 build_survivor_parts.py에서 2단계 GLB 두 개의 idle만 다시 만들었다. 이전 2단계 GLB와 나머지 19개 클립의 채널, 입력 시각, 출력값을 남녀 각각 대조해 일치했다. 1단계 파일을 유지했다. survivor_shapes.py와 survivor_wardrobe.py에서 짧은 머리의 묶은 부분을 더 안쪽으로 넣고 목 뒤와 티셔츠 밑단을 다듬었다.
- scripts/presentation/survivor_parts.gd와 tests/capture_survivor_parts.gd에서 체형과 의상에 따라 대기 중 팔 간격을 보정한다. 움직일 때 보정을 해제한다. 처음에는 목과 척추의 회전을 상쇄했으나 Godot 가져오기에서 키가 서로 다르게 줄어 최대 0.28도 기울었다. 흉곽과 목의 위치를 반대로 보정한 뒤 남녀 각각 601개 시점에서 시선 각도 차이와 머리 좌우 이동이 0으로 측정됐다. Blender 기준 어깨 상승 폭은 공통 크기에서 약 2.75~2.77mm다.
- verify_survivor_parts.py에서 대기 반복 경계, 머리와 양발 고정, 호흡 횟수와 폭을 확인했다. 신발·체형 검사도 통과했다. glTF Validator에서 남녀 각각 오류·경고 0건이다. 작업 중 첫 빌드의 회전축 형식 오류와 메모리 부족, 미리보기의 텍스처 로드 실패는 해당 결과를 버리고 순서대로 재실행해 해결했다.
- tests/unit/survivor_parts_test.gd에 시선·발·호흡 회귀와 팔 간격 초기화 검사 2건을 추가했다. 위 9개 파일 검사 73건 통과, 실패 0건, 종료 코드 0, 자원 해제 경고 없음. 실행 사본과 73개 파일의 해시가 일치한다. 1280×720 조작 검사 19개와 1600×900 바로가기 실행도 확인했다. 비교 영상은 build/parts/IdleComparison.mp4다.
- Blender에서 남녀 기본 체형과 골격·체지방·근육·허리·골반을 함께 최대로 둔 체형의 대기 키 0과 65를 검사했다. 맨손과 재킷·티셔츠·후드의 몸통 부분, 긴바지의 삼각형 교차는 없었다. 다른 모든 조합과 프레임은 미확인이다. 확대 시 목 뒤 경계와 일부 장신구 겹침이 남는다. 전체 check.sh 및 본편 적용은 진행하지 않았다.

## 2026-12-16 생존자 모델 우선 개선

- 이번 사용자 지시는 “모델 개선 먼저 완벽하게 해줘”다. 앞서 정한 “정면을 보고 차분히 서서 호흡만 작게”를 유지한다. 새 Tripo 생성과 본편 연결은 하지 않았다.
- tools/blender/build_survivor_parts.py, survivor_finish.py, survivor_wardrobe.py, survivor_shapes.py와 남녀 GLB를 수정했다. 기존 옷을 벗을 때 목 아래와 손목의 재킷 흔적을 안쪽으로 넣는다. 티셔츠의 목둘레·소매·가슴 주머니와 후드의 앞주머니, 운동화 끈·봉제선과 양말 윗단을 만들었다. 여성 반바지는 기존 남성용 긴 패턴을 골반과 허벅지에 맞추고 양쪽 밑단을 따로 마감했다. 운동복과 반바지는 정강이 메시를 공유한다.
- survivor_locks.py에서 긴 머리를 59개 다발로 만들었다. 가방을 메면 위로 모으고 얇은 상의만 입으면 등에 붙인다. survivor_accessories.py는 대기 자세에서 착용한 재킷·티셔츠·후드의 표면을 따라 끈을 만든다. 운동복은 티셔츠 끈을 공유한다. 비니, 모자, 수염의 표면도 보완했다. 머리와 끈은 미리 만든 형태를 전환하며 실시간 천·모발 충돌 시뮬레이션은 없다.
- scripts/presentation/survivor_parts.gd와 survivor_detail.gdshader에서 옷 조합에 맞게 위 보정과 피부색, 천 결, 손목의 법선 강도를 적용한다. tests/unit/survivor_parts_test.gd에서 갈아입기와 초기화, 가방을 벗을 때와 최대 체형의 팔 간격을 검사한다.
- tools/blender/verify_survivor_parts.py에 대기 키 0과 65에서 남녀 기본·최대 복합 체형의 맨손과 상의 몸통·하의 삼각형 교차 검사를 추가했다. 처음에 여성 최대 체형의 운동복이 손에 닿았다. 이 경우 팔 간격 상한을 1.07로 높인 뒤 상의 4종과 하의 3종 검사에서 교차가 없었다. 양쪽 어깨 상승 폭은 2.75~2.77mm이고 호흡은 한 주기 두 번이다. 신발·체형과 동작 4종의 총 4,764개 표본도 통과했다.
- build/parts/polish에 보관한 직전 모델과 남녀 각각 애니메이션 20개의 채널·시간·관절 데이터가 일치했다. glTF Validator 오류·경고 0건이고 미사용 정보는 남성 31건, 여성 28건이다.
- 걸을 때 후드 아래로 반바지 앞면이 비쳐 상의 앞판의 여유와 반바지 허리·허벅지의 안쪽 여유를 조정했다. verify_survivor_parts.py에 기본 체형에서 걷기 38개와 달리기 25개 키의 하단 앞판과 반바지 교차 검사를 넣었다. 남녀와 후드·티셔츠의 252개 비교가 모두 통과했다. 웅크린 이동은 별도 검사에서 35개 키 모두 허벅지 부근의 밑단과 반바지가 교차한다. 깊이 숙인 자세에서 밑단이 말리고 일부 각도에서 끈이 옷에 묻힌다. 확대하면 손목과 뒷목 경계도 일부 보인다.
- Godot 4.7.2의 검사 사본에서 9개 파일 74건 통과, 실패 0건, 종료 코드 0이다. 실제 창의 위젯 신호로 19개 항목 통과, 바로가기 실행·종료 코드 0이다. 최종 검사·촬영 로그에서 엔진 오류와 자원 해제 경고가 없었다. 사본과 생존자 부품 폴더 44개 파일, 관련 스크립트와 UID의 해시가 일치했다.
- build/parts에 최종 비교 자료를 저장했다. ModelPolish.jpg, ModelDetails.jpg와 Postures.jpg는 실제 창에서 촬영한 64장 중 일부다. SurvivorPolish.mp4는 고정 30fps로 600프레임을 촬영한 20초 영상이다. 실시간 성능과 모든 조합, 본편 생성과 저장·재접속, NPC·좀비 전환, 전체 tools/check.sh는 미확인이다. 현재 시안은 검토용이고 main에 합치지 않았다.

## 2026-12-16 웅크린 자세와 손목 보완

- 사용자는 “더 개선해봐”라고 했다. 2단계의 남녀 GLB와 미리보기 안에서 상의, 손목, 목선, 가방끈을 다듬었다. 확정한 얼굴과 정면 대기 동작은 유지한다. Tripo를 새로 호출하지 않았다.
- tools/blender/survivor_shapes.py, scripts/presentation/survivor_parts.gd, tests/capture_survivor_parts.gd에 웅크린 이동에서 재킷을 벗고 반바지를 입은 경우에만 쓰는 보정을 추가했다. 앞쪽 중심은 접히고 양옆은 덜 들리도록 하고 가방끈과 안쪽 허리도 보정했다. 걷거나 일어서거나 얼굴을 확대하면 해제한다. 실시간 천 시뮬레이션은 사용하지 않았다.
- tools/blender/survivor_wardrobe.py에서 목 뒤를 좁혀 곡면을 만들고 팔뚝 끝에서 손목을 연장했다. 단면의 계단 모양 때문에 첫 시도에서 검은 선이 보였다. 실제 경계면을 따라 정점을 이어 방향을 맞췄다. tools/blender/survivor_accessories.py에서 후드 가장자리와 끈, 금속 고리를 만들고 survivor_finish.py에서 상의 밑단의 겹친 안단을 정리했다. scripts/presentation/survivor_detail.gdshader는 어깨 봉제선과 피부색을 다듬었다.
- tools/blender/verify_survivor_parts.py에서 남녀 손목 정점 93개의 위치·법선·관절·가중치와 손목 삼각형 1,488개의 방향을 검사했다. 기본 체형에서 티셔츠·후드·운동복 상의와 반바지의 허리 둘레를 웅크린 이동 35개 키마다 비교했다. 210개 비교에서 교차가 없었다. 걷기·달리기 앞판 252개 비교와 신발 높이 4,764개 표본, 대기 호흡과 시선 검사도 통과했다.
- tests/unit/survivor_parts_test.gd에 보정 적용과 해제 검사를 추가했다. 첫 검사에서 보정 영역까지 올라오지 않는 남성 정강이에 보정값이 있다고 가정해 한 건이 실패했다. 실제 GLB 구성에 맞춰 해당 부품은 보정이 없음을 검사한다.
- 실행 사본에서 9개 파일 75건 통과·실패 0건, 위젯 검사 19건 통과, 실행 바로가기 종료 코드 0을 확인했다. 모델 폴더 44개 파일과 검사 대상 스크립트·UID가 일치했다. glTF Validator는 오류와 경고가 없고 미사용 정보가 남성 31건·여성 28건이다. 직전 모델과 동작 20개씩을 대조해 채널과 키 데이터가 일치했다.
- build/parts/refine0에 직전 파일을 보관했다. Godot 실시간 창의 전후 34장씩에서 비교 사진 SurvivorFit.jpg와 SurvivorFitDetails.jpg를 만들었다. SurvivorFit.mp4는 832×832, 30fps 고정 스텝, 600프레임이다.
- 남은 한계는 손바닥과 턱 아래의 옅은 색 경계, 깊게 숙일 때 상의 옆단과 가방끈이 몸에서 뜨는 현상이다. 최대·최소 체형의 전체 동작과 모든 중간 프레임은 미확인이다. 전체 tools/check.sh, 맵에서의 성능·서버 연결·본편 적용과 병합은 진행하지 않았다. 다음 후보는 몸을 숙일 때 팔을 벌리는 동작과 가방끈 밀착 보정이다.


## 2026-12-16 장신구 12종과 착용 보정

- 사용자 요청은 “의상이나 장신구가 좀 장착이 어색해, 그리고 장신구 종류도 좀 추가해줬으면 좋겠어”다. 새 장신구는 “셋 다”, 우선순위는 “모자·안경·마스크와 얼굴의 밀착 우선”으로 정했다.
- 남녀 공통으로 등산 모자, 사각 안경, 선글라스, 고글, 링 귀걸이, 나침반 펜던트 목걸이, 목도리, 크로스백, 힙색, 반장갑, 손목시계, 가죽 팔찌를 추가했다. 장신구 탭의 모자·안경·마스크·귀·목·가방·장갑·손목에서 부위마다 한 가지씩 고른다. 목도리를 두르면 후드의 목 부분을 숨기고 벗으면 복원한다.
- tools/blender에서 survivor_accessories.py와 survivor_shapes.py를 수정했다. 남녀 각각의 코와 볼 깊이로 천 마스크를 맞추고 턱 밑으로 가장자리를 접었다. 안경의 코받침과 마스크 착용 보정, 모자의 앞뒤 경사, 귀 주변과 긴 머리 보정을 추가했다. 짧은 머리에서 등산 모자보다 머리카락이 2.72mm 높게 남던 문제는 모자를 쓰는 동안 모든 머리에 같은 모자용 보정을 적용해 고쳤다. 여성의 묶은 머리를 없애면 드러나던 뒤통수와 재킷 안쪽에 덧댐을 붙였다.
- survivor_outdoor.py, survivor_wear.py, survivor_sling.py, survivor_trail.py, survivor_jewels.py를 추가했다. 백팩은 옷 표면을 따라가는 관절 가중치와 끈 두께를 수정했다. 재킷·티셔츠·후드별로 착용 보정을 바꾸며 이너는 티셔츠용 보정을 쓴다. scripts/presentation/survivor_parts.gd, tests/capture_survivor_parts.gd에서 표시 항목을 연결하고 tests/unit/survivor_parts_test.gd와 tools/blender/verify_survivor_parts.py에 복원·교체와 모자 관통 회귀 검사를 추가했다.
- assets/models/realpilot/survivor_parts의 GLB 2개를 다시 만들었다. 남성 52개, 여성 51개 메시다. 각 20개 동작의 채널 및 키 데이터가 build/parts/equip0 사본과 일치한다. glTF Validator 오류·경고 0건, 미사용 정보 남성 43건·여성 42건이다. Blender에서 모자 3종의 머리 윗부분 5,232개 표본 중 최소 여유는 7.38mm다. 손목 이음새, 대기 호흡과 발 고정, 옷과 손, 반바지 및 신발 4동작 검사를 통과했다.
- build/parts/compare_bag.py로 기본 체형의 재킷·티셔츠·후드, 동작별 키 3개, 양쪽 끈 각 46곳에서 끈 바깥면 중심선과 옷 표면 사이 최단거리를 비교했다. 각 성별과 동작마다 828개씩이다. 대기 중앙값은 남성 12.9→8.3mm, 여성 13.0→8.3mm, 웅크린 이동은 13.2→8.7mm와 13.5→8.8mm다. 두께를 포함한 거리다. 여성 달리기에서 95백분위는 30.4→26.5mm로 여전히 큰 구간이 있다.
- 장신구 화면에서 1280×720 조작 검사 45건을 통과했다. 메뉴 높이는 495px이고 사용 가능 높이는 503px이다. 작업본과 실행 사본의 49개 파일 해시가 일치한다. 검토 중 조건문 삽입 위치 오류로 한 차례 창이 뜨지 않아 visible_names 안으로 옮겼다. 마스크 옆면에서 턱이 나오는 문제는 턱 안쪽에서 바깥으로 방사형으로 표면을 찾아 수정했다.
- 첫 영상에서 모델을 바꾼 뒤 한 프레임만 선택한 자세가 나오고 대기로 복귀했다. 검토 창에서 트리에 추가한 직후 게임용 이동 타이머를 비활성화했다. 회귀 검사를 추가했고, 다시 찍은 9개 구간의 처음·중간·끝 클립과 동작을 확인했다. 최종 실행 사본의 tools/run_tests.sh 필터 9개 파일에서 78건 통과·0건 실패, 달리기 유지 확인을 포함한 1280×720 조작 검사 46건 통과다. 바로가기는 외형 창 캡처와 종료 코드 0을 확인했다.
- build/parts/SurvivorFaceFit.jpg에 전후 사진을, SurvivorAccessories.jpg에 조합 예시를, SurvivorAccessories.mp4에 네 동작의 검토 영상을 저장했다. Godot 고정 스텝 30fps, 832×832, 675프레임이다. 모자와 마스크의 측면, 양쪽 귀와 안경, 후드와 소매·가방을 확인했다. 일부 긴 머리와 후드의 겹침, 여성 짧은 머리에서 뒤 목 덧댐 경계, 달릴 때 가방끈과 옷 사이 틈은 다음 보정 후보다. 모든 체형·조합의 전 프레임, 본편 성능·네트워크와 전체 tools/check.sh는 미확인이다. 2단계 검토 창에 한정하며 본편 편입과 병합은 하지 않았다.


## 2026-12-16 상의별 백팩 끈과 후드·뒷목

- 사용자는 “개선해”라고 했다. 직전 2단계에서 남은 달리기 중 백팩 끈 들뜸, 긴 머리와 후드의 겹침, 짧은 머리의 여성 재킷 뒷목 경계를 보정했다. 원본과 직전 제작 파일은 build/parts/drape0에 보관했다.
- tools/blender/survivor_accessories.py에서 백팩 본체는 공유하고 재킷, 티셔츠, 후드, 이너 네 종류의 끈을 각 상의의 관절 가중치로 따로 제작했다. survivor_shapes.py의 웅크림 보정은 실제 표시되는 끈에 적용한다. scripts/presentation/survivor_parts.gd에서 상의와 가방에 따라 끈을 하나만 표시하며 탈착 시 해제한다.
- survivor_wardrobe.py에서 별도 후드와 중복되던 원래 후드의 분리된 68개 정점을 제거했다. survivor_accessories.py에서 목 안감을 덧댔다. survivor_locks.py에서 백팩 위로 묶은 머리 길이와 모자 뒤챙의 여유를 보정했다. survivor_outdoor.py에서 여성 목덜미의 덧댐 양쪽을 안으로 접었고 재킷 염색도 따라간다. assets/models/realpilot/survivor_parts 안 남성 56개, 여성 55개 메시의 GLB를 다시 만들었다. 동작 20개씩의 채널과 키는 동일하다.
- 동일한 재킷·티셔츠·후드, 동작별 자세 3개, 끈 좌우 중심선 46곳씩, 남녀 각각 동작당 828개를 비교했다. build/parts/drape_cmp.py에서 끈 바깥면과 옷의 거리 95백분위는 남성 달리기 19.6→10.1mm, 여성 달리기 26.5→10.6mm, 남성 웅크린 이동 17.0→9.8mm, 여성 웅크린 이동 18.9→10.8mm였다. 끈 두께를 포함한다.
- tools/blender/verify_survivor_parts.py에 이너까지 네 상의의 끈 거리와 후드·등산 모자 교차 검사를 추가했다. 기본 체형의 착용 회귀 검사용 거리 상한은 재킷 16mm, 나머지 13mm로 뒀다. Blender 검사에서 손목·호흡·발·반바지와 추가 항목 모두 통과했다. 별도 build/parts/drape_all.py에서 대기 12개, 걷기 38개, 달리기 25개, 웅크린 이동 35개씩 남녀 총 220개 키에 백팩 유무를 각각 대조했다. 긴 머리와 후드 몸판·접힌 후드, 모자 보정 머리와 등산 모자의 삼각형 교차 0건이다.
- tests/unit/survivor_parts_test.gd에 끈 교체·제거, 모자와 가방 동시 착용·해제 검사를 추가했다. 실행 사본에서 tools/run_tests.sh 9개 파일 78건 통과, 실패 0건이다. glTF Validator 오류·경고 0건, 미사용 정보 남성 47건·여성 46건이다. 실행 사본과 작업본 GLB 2개·스크립트 3개 해시 일치, 바로가기 캡처 종료 코드 0, git diff --check 통과다.
- build/parts/drape_before와 drape_after에 Godot 실시간 창 사진을 각 48장 저장했다. 전후 비교는 SurvivorHoodFit.jpg, SurvivorStraps.jpg, 20초 600프레임 검토 영상은 SurvivorDrape.mp4다. 긴 머리가 옆에서 다소 뻣뻣하게 뻗고 뒷목 덧댐은 원래 재킷과 질감 차이가 있다. 모든 체형·조합과 중간 프레임, 전체 tools/check.sh와 본편 적용·성능은 미확인이다. 다음 개선 후보는 머리끝의 자연스러운 움직임이다.

## 2026-12-16 긴 머리와 옷자락의 움직임

- 사용자는 “개선해”라고 했다. 앞서 정한 “정면을 보고 차분히 서서 호흡만 작게”를 유지하고 남녀의 걷기·달리기·웅크린 이동에 머리와 옷의 움직임을 더했다. 범위는 2단계 검토 창이다. 이전 제작본은 build/parts/sway0에 있다.
- tools/blender/survivor_sway.py에서 머리와 골반의 움직임에 따라 머리 중간·끝·들림, 밑단의 끌림·들림을 주기적으로 계산한다. build_survivor_parts.py가 두 GLB와 scripts/presentation/survivor_sway_data.gd를 함께 만든다. survivor_parts.gd는 표시 중인 부위와 변형 번호를 외형을 바꿀 때 보관하고 현재 동작의 재생 시점에 맞춰 보간한다. 바람이나 실시간 충돌 물리는 추가하지 않았다.
- survivor_locks.py에서 끝을 조금 안으로 휘게 했다. 뒤통수에 긴 머리가 시작하는 경계가 일자로 보여 뿌리 높이를 다르게 하고 두피 안에 넣었다. 백팩을 메면 묶은 머리는 움직임을 28%로 줄인다. 첫 제작본에서 달릴 때 끝이 후드에 들어가 survivor_accessories.py에서 긴 머리를 선택할 때 접힌 후드 뒤쪽을 눌렀다. 재킷과 연결되는 바지·덧댐은 같은 움직임을 공유하며 다른 상의를 고르면 해제한다.
- build/parts/sway_mm.cjs에서 기본 크기 GLB의 뼈 변환 전 정점으로 측정한 최대 추가 이동은 긴 머리 걷기 27.2~27.3mm, 달리기 44.3~44.4mm, 웅크린 이동 23.8mm다. 달릴 때 티셔츠 18.5~19.6mm, 후드 15.6~15.7mm, 이너 9.6~10.3mm, 재킷 9.1~9.3mm다.
- tools/blender/verify_survivor_parts.py의 착용·보행 검사에 움직임을 반영했다. 남녀 모두 기존 호흡·발 접지·손목·상의와 반바지·끈 거리 검사를 통과했다. 남녀 각 20개 동작의 채널과 키가 이전과 일치한다. glTF Validator 오류·경고 0건, 미사용 정보 남성 47건·여성 46건이다. 작업본과 실행 사본의 스크립트·UID·모델 7개 해시 일치, git diff --check 통과다.
- tests/unit/survivor_parts_test.gd에 반복 경계, 일시정지, 가방·상의 교환, 대기 복귀 검사를 추가했다. 첫 실행에서 웅크린 이동의 원본 재생이 끝났고 재검사에서 동작 이름의 StringName과 String 비교가 실패했다. 검토 창과 똑같이 반복 모드를 적용하고 검사 뒤 복원하며 이름은 String으로 변환해 대조한다.
- 후속 확대 확인에서 뒤통수 경계가 남아 정수리 곡선 연장과 survivor_detail.gdshader의 긴 머리 결·광택 보정을 추가했다. 모자 안쪽에서도 뿌리를 연장한 시도는 등산 모자와 교차했다. 모자 착용 시 이전에 검증한 낮은 형태로 전환하도록 고쳤다. 최종 Blender 검사와 build/parts/sway_check.py의 기본 체형 대기 12·걷기 38·달리기 25·웅크린 이동 35개씩 남녀 220개 자세 검사에서 백팩 유무에 따른 긴 머리와 후드·등산 모자·백팩의 검사 대상 교차 0건이다. 선행 7개 파일에 셰이더까지 최종 8개 해시 일치, glTF 오류·경고 0건이다.
- 최종 실행 사본의 tools/run_tests.sh 9개 파일 79건 통과·실패 0건이다. 바로가기 실행은 여성 후드 차림 달리기 화면 캡처 및 종료 0이다. 조작 검사는 기존 사진 경로 중복으로 한 번 거부돼 새 경로로 다시 진행한 결과 1280×720에서 46건 통과·오류 0건이다. Godot 전후 촬영은 build/parts/sway_before와 sway_crown에 각각 600장이다. 여덟 구간의 클립·재생 위치 40개씩 대조해 일치했다. 비교 사진은 SurvivorSway.jpg, 영상은 SurvivorSwayCompare.mp4와 SurvivorSway.mp4다.
- 확대하면 정수리와 긴 머리의 색·질감 차이가 있고 일부 다발이 굵어 보인다. 전 체형·장비 조합의 모든 중간 프레임, 본편 적용·성능 및 전체 tools/check.sh는 미확인이다. 다음에는 정수리 색과 가는 머릿결, 짧은 머리의 뒷목 덧댐 질감을 맞추는 것을 권장한다.

## 2026-12-16 정수리와 머릿결, 여성 재킷 뒷목 마감

- 사용자는 “정수리랑 머리카락, 뒷목 의상 질감까지 개선해줘”라고 했다. 승인된 남녀 시안과 자세, 동작을 유지하고 기존 2단계 검토 모델을 수정했다. 새 외부 생성은 없으며 이전 파일은 build/parts/fiber0에 보관했다.
- tools/blender/build_survivor_parts.py와 survivor_locks.py에서 원래 머리 표면에 광선을 쏴 뿌리의 높이와 곡선을 맞추고, 머리 다발을 59개에서 128개로 늘렸다. 안쪽 다발과 가는 바깥 다발의 폭을 다르게 하고 표면의 조명 방향을 머리 흐름에 맞췄다. 여성 모델이 백팩을 메거나 모자를 쓸 때 옷깃과 뒤챙을 모두 피하도록 머리끝의 위치와 눌림 순서를 고쳤다.
- tools/blender/survivor_outdoor.py에서 목덜미 머리와 재킷 덧댐에 주름과 봉제선을 추가했다. 돌려 접은 옷감의 끝이 목 앞쪽으로 튀어나오는 현상을 고쳤다. 긴 머리에서 덧댐을 아래로 많이 눌렀던 시도는 백팩과 함께 착용한 뒤 사선에서 목이 드러났다. 윗단을 유지하며 깊이 방향으로 눌렀다.
- scripts/presentation/survivor_parts.gd와 survivor_detail.gdshader에서 기본 색과 염색에 같은 머릿결·직물 표현을 적용했다. tests/unit/survivor_parts_test.gd에 염색과 해제, 재킷 전환, 머리 길이와 옷깃 눌림 조합을 추가했다. 초기 체형 검사 한 건은 자동 옷깃 보정을 슬라이더로 취급했다. 긴 머리에서 모든 체형의 눌림이 1인지 따로 대조한다.
- assets/models/realpilot/survivor_parts의 남녀 GLB에서 긴 머리는 각각 11,800→29,696개 정점, 22,420→57,344개 삼각형이다. 남성 파일은 41,796,316→46,730,440바이트, 여성 파일은 41,242,464→46,541,756바이트다. 모자 3종에 대한 풀어 둔 머리와 묶은 머리 교차 검사, 이동 시 재킷 덧댐 검사도 tools/blender/verify_survivor_parts.py에 추가했다. 기본 체형의 대기, 걷기, 달리기, 웅크린 이동을 사용했다.
- glTF Validator 오류·경고 0건, 미사용 정보 남성 47건·여성 46건. 남녀 각 20개 동작의 채널과 키가 이전과 일치하고 작업본과 실행 사본의 모델·스크립트 등 8개 해시가 같다. git diff --check 통과.
- 최종 tools/run_tests.sh 9개 파일 80건 통과·실패 0건, 1280×720 장신구 조작 46건 통과. 실행 바로가기로 여성 긴 머리와 재킷·백팩 조합을 열고 캡처와 종료 코드 0을 확인했다. Blender 기본 검사와 build/parts/sway_check.py에서 남녀 220개 자세, fiber_strides.py에서 여성 재킷 110개 자세에 대해 검사한 머리카락과 후드·뒤챙·백팩·재킷의 교차가 없었다. 첫 결과에서 등산 모자와 간섭해 여성 긴 머리의 모자 눌림을 조정하고, 백팩을 멘 채 달릴 때의 보정은 묶은 위치를 잡은 뒤 적용했다.
- build/parts/fiber_before·fiber_done에서 전후 20장씩 비교했다. SurvivorHairFinish.jpg, SurvivorCrown.jpg, SurvivorCollarFinish.jpg, SurvivorFinishDetails.jpg와 SurvivorHairAndCollar.mp4(832×832, 30fps 고정 스텝, 450프레임)를 저장했다. 앞목에 튀어나온 붉은 덧댐은 사라졌고 가방 사선에서 보였던 구멍은 줄었다. 근접 화면에서 짧은 머리의 뒷목 경계, 일부 모자 속 잔머리, 여성 재킷 오른쪽 어깨가 끈에 비치는 부분은 남아 있다. 본편 적용이나 병합은 하지 않았다. 실제 프레임 성능, 전 체형·조합의 중간 프레임 및 전체 tools/check.sh는 미확인이다. 다음 검토에서는 어깨끈과 여성 재킷이 맞닿는 부분을 우선 권장한다.

### 2026-12-16 2단계 어깨끈과 짧은 머리 뒷목

- 사용자 요청 “어깨랑 가방끈 밀착, 짧은 머리 뒷목 마감도 개선해줘”. 기존 남녀 시안의 커스터마이징 미리보기에서 진행했다. 원본 모델, 본편 캐릭터 선택 화면, 저장·네트워크 규칙은 변경하지 않았다.
- tools/blender/survivor_accessories.py와 새 survivor_straps.py, build_survivor_parts.py에서 상의에 맞춰 끈의 경로와 관절 가중치를 계산한다. 옷깃은 안으로 접고 어깨 패드와 옷이 교차하는 곳은 제작 시 자세별로 눌림을 계산해 pack_press에 저장한다. scripts/presentation/survivor_parts.gd에서 백팩 착용 중에만 눌림을 적용한다. 분리한 끈의 중심선 검사만으로는 양쪽 가장자리에서 옷이 튀어나오는 현상을 잡지 못했다.
- survivor_outdoor.py, survivor_shapes.py, scripts/presentation/survivor_detail.gdshader에서 여성 모델의 묶은 머리 흔적을 접고 뒷목을 둥글게 덮었다. 끝을 가늘게 처리한 잔머리와 굽은 다발을 추가하고 모자 아래 윗부분만 눌렀다. 원래 남성 짧은 머리는 이 덧댐을 쓰지 않는다.
- assets/models/realpilot/survivor_parts/parts_male.glb 47,070,912바이트, parts_female.glb 47,479,004바이트. glTF Validator 오류·경고 0건, 미사용 정보 47·46건. 이전 모델과 남녀 각각 동작 20개의 채널과 키가 일치했다. 실행 사본 8개 파일 해시 일치, git diff --check 통과.
- tools/blender/verify_survivor_parts.py에 모자 세 종류와 뒷머리 교차, 옷과 양쪽 어깨 패드 겉면의 교차 검사를 추가했다. 기본 체형 네 동작에서 끈 중심선 간격의 95백분위는 남성 최대 11.8mm, 여성 최대 12.8mm로 기존 허용치 안이다. build/parts/strap_keys.py로 남녀×상의 4종×체형 3종×100자세(대기 2, 걷기 38, 달리기 25, 웅크려 걷기 35)를 확인했다. 첫 전수 검사에서 여성 큰 체형 기본 이너 달리기 한 자세에 교차가 남아, 제작 시 표본 사이의 키까지 다시 검사했다. 최종 결과 2,400건 중 어깨 패드 겉면과 옷 교차 0건이다. 검사 범위는 양쪽 끈의 4~28행, 버클이나 끝단·시뮬레이션 중간 보간은 제외한다. 로그는 build/parts/ten_*.log에 있다.
- tests/unit/survivor_parts_test.gd에서 네 상의 착용·해제 시 눌림 복원, 모자 3종과 여성 뒷머리의 보정을 검사했다. Godot 4.7.2 Stable에서 tools/run_tests.sh로 9개 파일 80건 통과·실패 0건, 1280×720 조작 검사 46건 통과, 바로가기 실행 및 백팩 화면 저장 후 종료 코드 0. 이전과 최종 실제 창 각 28장(build/parts/strap_before, strap_done_shots). SurvivorShoulders.jpg, SurvivorPackFit.jpg, SurvivorNape.jpg와 SurvivorPackAndNape.mp4(832×832, 고정 30fps 450프레임)를 저장했다.
- 붉은 재킷이 양쪽 끈에 비치던 현상과 여성 짧은 머리의 고무줄, 목 중앙이 파였던 부분은 비교 화면에서 사라졌다. 밝은 염색의 근접 후면에서는 위아래 머릿결의 차이와 오른쪽 옷깃 안쪽의 짙은 모서리가 조금 보인다. 다음 미술 검토에서는 이 경계와 실제 플레이 거리의 화면을 확인한다. 본편 적용·병합은 하지 않았다. 모든 조합, 실제 FPS, 전체 tools/check.sh는 미확인이다.

### 2026-12-16 2단계 밝은 머리 연결부와 재킷 오른쪽 안깃

- 사용자 “다음”. 앞서 남긴 여성 짧은 머리 염색 경계와 재킷 안쪽의 검은 모서리를 2단계 검토 창에서 개선했다. 남성 모델과 원본 스캔, 본편에는 적용하지 않았다.
- tools/blender/build_survivor_parts.py에 여성 뒷머리의 공통 좌표를 넣었다. survivor_outdoor.py에서 얇은 다발의 조명 방향을 둥글게 맞추고 재킷 뒤에 옷감 안단을 접어 넣었다. 첫 고정 안단은 짧은 머리와 겹쳤다. 최종 안단은 고개를 따라 움직이며 긴 머리에서는 안쪽으로 접힌다. scripts/presentation/survivor_parts.gd와 survivor_detail.gdshader에서 윗머리와 뒷목에 염색과 결 무늬를 연결한다. assets/models/realpilot/survivor_parts/parts_female.glb를 갱신했다. 남성 GLB 해시는 동일하다.
- tools/blender/verify_survivor_parts.py에서 후면 5개 방향으로 대기 자세의 틈을 검사했다. 백팩 유무 각각 400개 광선 통과. 긴 머리 표본 검사 통과. 별도 검사에서 여성 기본 체형의 대기 299, 걷기 38, 달리기 25, 웅크린 이동 35개 키 모두 얼굴과 짧은 머리 덧댐이 안깃을 뚫지 않았다. 남녀 각 20개 동작 일치. glTF 오류 및 경고 0건. 실행 사본 8개 파일 해시 일치.
- tests/unit/survivor_parts_test.gd에 염색과 원래 머리로 복귀하는 검사를 추가했다. 색상 진단용 임시 스크립트는 정적 타입 누락으로 중단돼 타입을 수정했고 판별은 광선으로 진행했다. D 드라이브 여유가 적어 C 임시본도 시도했으나 환경 셰이더와 조명 설정 누락으로 첫 검사와 캡처는 채택하지 않았다. 기존 프로젝트 검토 창에서 tools/run_tests.sh 9개 파일 80건 통과, UI 조작 46건 통과. 같은 조명과 각도로 전후 각 24장을 저장했다. build/parts/SurvivorDye.jpg, SurvivorFacing.jpg, SurvivorDistance.jpg, SurvivorDyeAndCollar.mp4(832×832, 30fps, 450프레임).
- 회색과 금발에서 가로 경계가 줄고 짧은 머리에서 검은 안깃이 가려졌다. 극근접에서는 귀 뒤 결 방향 차이가 조금 보이며 긴 머리와 백팩을 함께 착용한 사선 화면에서 안깃 그늘이 일부 남는다. 전체 체형·보간, 본편 카메라와 FPS, 전체 tools/check.sh 미확인. 병합하지 않았다.

### 2026-12-16 2단계 연동 회귀 점검 (Claude)

- 사용자 “모델은 너가 만들고 작업은 cloude 시켜”. 분담은 Codex가 모델·재질·셰이더·렌더를 맡고, Claude가 연동 코드와 회귀 검증을 맡는다. 이번 점검에서는 GLB, Blender 스크립트, survivor_detail.gdshader를 수정하지 않았다.
- scripts/presentation/survivor_parts.gd를 확인했다. `apply()`는 보이는 부품마다 모든 보정값을 처음부터 다시 정한다. 대상은 pack_press, neck_fit, hood_fold, hair_bundle(_hat), pack_/sling_/hip_ 상의 보정, under_hat, trim, tuck이다. `_tint()`도 `join_crown`, `neck`, `neutral_cuff`, `intensity`, `tint`, `skin_gain`을 매번 다시 지정한다. 원래 머리로 돌아가면 재질을 해제한다(`material_override = null`). 숨긴 부품에 남은 값은 다시 보일 때 갱신된다. 검토 창(tests/capture_survivor_parts.gd)은 성별마다 따로 SurvivorParts를 만들고 외형 값을 `_saved`에 나눠 둔다. 따라서 남녀 사이에 재질이나 보정값이 넘어가는 경로는 없다.
- 실제 연동 결함은 찾지 못했다. 그래서 세 gd 파일은 바꾸지 않았다. build/parts/test 사본에만 임시 비교 테스트를 넣었다. 성별마다 고정 시드 20261216으로 60단계 무작위 전환을 했다. 바꾼 항목은 머리 3종, 밝은 염색 위주의 머리색, 눈썹과 수염 색, 겉옷과 상의, 하의, 모자, 백팩·크로스백·힙색, 목·마스크·장갑·안경·손목·귀, 정지·이동·웅크림이다. 매 단계 같은 값을 새 모델에 적용해 비교했다. 비교 항목은 보이는 부품 전체의 표시 여부, 모든 셰이프 키 값, 재질 유무와 19개 셰이더 매개변수다. 마지막에는 기본값 복귀도 비교했다.
- 결과는 여성 0건, 남성 0건 불일치다. 검출력도 확인했다. `join_crown`이 켜질 때만 갱신되게 일부러 망가뜨리자 여성에서 20건을 잡았다. 남성은 이 기능이 여성 전용이라 0건이다. 확인 후 원래 코드로 복원했다. 사본 세 gd가 작업본과 같은지 cmp로 확인했고, 임시 테스트 파일은 지웠다.
- Godot 4.7.2 Stable에서 사본의 tools/run_tests.sh --files=survivor_parts_test 13건이 모두 통과했다. 같은 실행에서 임시 비교 테스트는 여성 차례에 텍스처 디코딩 메모리 할당이 실패해 중단됐다. 당시 여유 가상 메모리는 약 2.3GB였다. 텍스처를 붙잡는 인스턴스를 하나 더 두고 비교 테스트만 다시 돌려 통과했다. 로그는 C:/Users/박서준/AppData/Local/Temp/zss-parts-probe/run1~3_mutant.log다.
- 미확인 항목은 실제 창 화면, 체형 슬라이더 전 범위와 전환을 섞은 조합, 재생 중 흔들림 표본, 전체 tools/check.sh다. 본편 적용·병합·커밋은 하지 않았다.

### 2026-12-16 C안 3A 외형 값 공통 정의 (Claude)

- 사용자 지시 “다음 진행해”. 3단계 "생성 화면에서 실제 입장까지"의 첫 작업이다. 분담은 이전과 같다(“모델은 너가 만들고 작업은 cloude 시켜”). Codex는 모델·셰이더·렌더를, Claude는 연동과 테스트를 맡는다. 모델, Blender 스크립트, 셰이더, GLB, survivor_parts.gd는 바꾸지 않았다.
- 새 파일 scripts/domain/player/survivor_look.gd(`SurvivorLook`)는 노드에 의존하지 않는 순수 데이터다. 수치 26개, 외모 선택 6개(머리·눈썹·수염의 모양과 색), 의상·장신구 선택 14개를 정의한다. 맨 처음 메모의 "17개 선택"은 구버전이고 현재는 20개다. 제공 함수는 기본 문서 `default_document(sex)`, 엄격 검증 `check_document(raw)`, 검토 창 값을 문서로 바꾸는 `from_values(sex, values)`, 모델 적용 값으로 돌리는 `to_values(document)`, 값 하나 검사 `is_valid_value(key, value)`다. 문서는 `{"sex", "base", "outfit"}` 형태이고 수치는 0.01 단위 정수로 저장해 JSON을 거쳐도 그대로 돌아온다.
- 거부하는 입력은 다음과 같다. 모르는 키, 문자열이 아닌 키·선택지(StringName 포함), 숫자가 아닌 수치(bool·문자열·null), NaN·무한대, 범위 밖 값, 정수가 아닌 저장 수치, 잘못된 성별, 재킷에 티셔츠가 아닌 상의, 여성의 수염. 빠진 키는 기본값으로 채운다(P2-162). 마스크 아래의 남성 수염은 유효하다. 의상 선택은 아이템을 지급하지 않고 소유권도 검사하지 않는다.
- tests/capture_survivor_parts.gd를 공통 정의에 연결했다. `_valid_value`는 `SurvivorLook.is_valid_value`를 부른다. `apply_config`는 시작 설정을 정규화한 뒤(상의를 고르면 재킷을 벗김, 여성 수염 없음) `SurvivorLook.from_values`로 검증하고, 실패하면 모델을 불러오기 전에 거부한다. 남녀 전환, 초기화, 마스크 아래 수염 기억은 그대로다.
- 기존 13칸 `AppearanceCatalog`·`CharacterProfile`·`CharacterRules`, 저장, RPC, 프로토콜 번호, 본편 생성 화면은 바꾸지 않았다. docs/09 §14.24에 "세부 외형 정의" 단락을, docs/15에 §41(L3A-01~09)을 추가했다. tests/test_tiers.cfg에 survivor_look_test를 p1로 등록했다.
- 새 tests/unit/survivor_look_test.gd에는 8개 시험이 있다. 검토 창 GROUPS·LABELS·OPTIONS·NONNEGATIVE와 SurvivorParts.ONE_SIDED가 정의와 일치하는지 확인한다. 기본값이 스캔 모델과 같은지(visible_names 비교) 본다. 두 성별에서 모든 선택지를 왕복시키고(127건 허용, 여성 수염 3건 거부), 26개 수치의 모든 0.01 단계를 JSON 왕복과 정수 저장으로 검사한다. HSlider가 실제로 보고하는 값, 양 극단과 검토 창 편집값의 왕복을 확인한다. 불량 문서 40건과 불량 값 12건이 거부되고 입력이 바뀌지 않는지 본다. 13칸 기본 선택의 JSON 왕복도 확인한다.
- build/parts/test 사본에 바뀐 파일만 동기화했다(survivor_look.gd, capture_survivor_parts.gd, survivor_look_test.gd, test_tiers.cfg). Godot 4.7.2 tools/run_tests.sh --files=survivor_look_test,survivor_parts_test,test_tiers_test,project_scripts_compile,character_rules_test,character_creation 결과는 96건 통과, 실패 0건이다. 첫 실행에서는 13칸 JSON 비교를 문자열로 해서 키 순서 때문에 1건이 실패했고, 내용 비교로 고쳤다. 실제 창의 검토 창 조작 검사(tests/equipment_ui.gd)는 46건 통과, 오류 0건, 종료 코드 0이다. 로그와 캡처는 C:/Users/박서준/AppData/Local/Temp/zss-parts-probe/3a_*다.
- Git Bash의 `sed -i`가 CRLF 파일을 LF로 바꿨다(test_tiers.cfg, docs/09). core.autocrlf=true에서 git diff는 추가 줄만 보이는 것을 확인했다.
- 3B 연결점: 저장 스키마(PlayerState.character에 세부 외형 문서를 넣을 위치와 schema_version), 13칸 → 세부 외형 대응표, CharacterNet 전송 형식과 PROTOCOL_VERSION, 서버 생성 요청에서 `check_document` 호출, 본편 생성 화면 전환, 시작 의상 지급·소유권. 미확인 항목은 본편 생성 화면, 저장·재접속, 두 프로세스 연결, 전체 tools/check.sh다. 커밋·병합은 하지 않았다.

### 2026-12-16 C안 3B 세부 외형 서버 저장 (Claude)

- 조정자 지시(그대로): "이번 목표는 서버 도메인의 캐릭터 생성·복사·플레이어 저장 및 실제 재로드에서 선택한 SurvivorLook 세부 외형을 정확히 유지하는 것." "표현할 수 없는 구형 선택을 새 기본값으로 조용히 대체하거나 임의 캐릭터 외모에 덮어쓰지 마라." "UI·RPC·프로토콜 전환은 다음 3C".
- 3A 문서 공백: docs/09는 저장소에 CRLF로 저장되어 있다(`git ls-files --eol` i/crlf w/crlf). `git diff --check`가 새 줄 1291~1303을 지적한 원인은 줄 끝 CR이다. 실제 끝 공백은 추가한 줄 32개 중 0개이고, `git -c core.whitespace=cr-at-eol diff --check`는 출력 없이 종료 코드 0이다. 기존 줄과 저장소 설정은 바꾸지 않았다.
- 결정 사항: `CharacterProfile.look`에 정수 문서를 따로 둔다. 플레이어 파일은 v5 그대로이고 `look`은 선택 키다(`traits` 선례). 13칸에서 세부 외형을 만들어 내지 않는다. 성별이 어긋나면 요청은 `look_sex_mismatch`로 거부하고 파일은 문서를 거부한다. 지금 데이터로 받아들일 수 없는 저장 세부 외형은 그대로 두고 경고만 남긴다. 사망 뒤에는 새 요청의 세부 외형을 쓴다. 생성이 필요 없는 서버에서는 이전 캐릭터의 세부 외형을 이어받는다. 의상은 아이템을 만들지 않는다. docs/09 §14.24 "세부 외형 저장"과 docs/15 §42 L3B-01~06에 적었다.
- 바꾼 파일: `scripts/domain/player/character_profile.gd`, `character_rules.gd`, `scripts/services/world/server_world.gd`, `tests/unit/survivor_look_persistence_test.gd`(새 파일), `tests/test_tiers.cfg`, docs/09, docs/15. RPC·프로토콜·UI·GLB는 바꾸지 않았다.
- 검증(build/parts/test, Godot 4.7.2 `tools/run_tests.sh`, 순차 실행):
  - 새 테스트 9/0.
  - 변이 검사: 저장 시 `look`을 빼고 사본을 얕게 복사하게 바꾸면 2개가 실패한다(검출력 확인). 원본은 복원했다.
  - 관련 11개 파일 148/0: survivor_look, character_creation, character_rules, permanent_death, trait, trait_effect, save_service, skill, test_tiers, project_scripts_compile.
  - 5개 파일 85/0: character_net, character_creation_screen, character_presentation, background_save, world_cell_save.
- 미확인: 전체 `tools/check.sh`, 두 프로세스 실제 접속, 본편 생성 화면.
- 3C에서 이어 할 일: RPC `_rpc_request_create_character`에 세부 외형 인자를 넣고 `PROTOCOL_VERSION`을 올린다. 복제 행과 `ClientCharacterState`에 세부 외형을 넣는다. 생성 화면이 `SurvivorLook.from_values`로 요청을 만들고, 표시 쪽은 `SurvivorParts`로 세부 외형을 적용하며 세부 외형이 없는 캐릭터는 13칸으로 표시한다.

### 2026-12-16 C안 3C 세부 외형 요청·복제 (Claude)

- 사용자 지시(조정자 경유, 그대로): "모델은 너가 만들고 작업은 cloude 시켜", "다음 진행해". 조정자 범위: "CharacterNetModule 요청 및 실제 클라이언트 호출 경로에 선택적 세부 외형을 연결", "ClientCharacterState까지 유효한 세부 외형을 독립 복제", "과거에 저장돼 오늘 검증이 안 되는 look은 저장을 훼손하지 않고 전송에서 제외".
- 결정 사항:
  - 프로토콜 29를 30으로 한 번만 올렸다.
  - 생성 RPC에 5번째 인자 look(null 또는 문서)을 추가했다. 서버는 형태만 검사(bad_type, payload_too_large)하고 내용은 3B 검사에 맡긴다.
  - 행에 공개 키 look을 추가했다. 오늘 검증을 통과하는 문서이고 13칸과 성별이 같을 때만 넣는다.
  - 클라이언트는 완전한 문서인지와 성별 일치를 검증한다. look이 없는 행은 이전 세부 외형을 지운다.
  - 개발용 `--character-look=`을 추가했고, 13칸 성별은 세부 외형을 따른다.
  - docs/09 §14.24 "세부 외형 전송", docs/15 §43 L3C-01~05에 적었다.
- 별도 프로세스 스모크에서 발견해 고친 결함: 화면 없는 클라이언트가 여성 세부 외형을 보내면 13칸이 기본(남성)이라 look_sex_mismatch로 거부됐다. 그래서 `game_bootstrap.gd`가 13칸 sex를 세부 외형의 성별로 채운다.
- 바꾼 파일:
  - `scripts/core/build_info.gd`, `launch_config.gd`, `game_bootstrap.gd`
  - `scripts/services/multiplayer/character_net_module.gd`, `client_character_state.gd`
  - `tests/integration/survivor_look_net_test.gd`(새 파일), `tests/test_tiers.cfg`
  - `tests/integration/character_net_test.gd`: 위조 직접 호출 인자를 고치고, 인자 초과 거부 검사를 6개 인자로 바꿨다.
  - 프로토콜 30 단언으로 바꾼 통합 테스트 12개(consume, container, ground_transfer, inventory, npc_debug, npc_dialogue, npc, posture, rest, structure, trade, treat_other).
  - docs/09, docs/15
- 검증(build/parts/test, 변경 파일 sha256 일치 확인 뒤 Godot 4.7.2 `tools/run_tests.sh` 순차 실행):
  - 새 테스트 6/0.
  - 변이 검사(서버가 look을 보내지 않게 바꿈)에서 2개가 실패해 검출력을 확인했고, 원본은 복원했다.
  - 1묶음 147/0: survivor_look_net, character_net, character_creation_screen, network_session, character_presentation, survivor_look_persistence, survivor_look, character_creation, character_rules, test_tiers, compile.
  - 2묶음(프로토콜 단언 통합 12개) 96/0.
- 별도 프로세스 스모크(서버 1 + 클라이언트 프로세스 5, 헤드리스, `C:/Users/박서준/AppData/Local/Temp/zss-parts-probe/smoke3c/192052/`):
  - 세부 외형 클라이언트 A, 13칸만 쓰는 B, 잘못된 세부 외형을 보낸 D(서버가 look_value_out_of_range로 거부하고 캐릭터 없음), 늦게 접속한 C, A의 재접속.
  - 모든 프로세스가 종료 코드 0이고, 클라이언트의 행 거부 경고는 0건이었다.
  - 저장 파일에서 Look A는 여성 세부 외형(키 46개, jaw −100, age 100)이었고, Plain B와 Late C는 look이 없었다.
  - 첫 실행에서는 위 성별 결함으로 A가 거부됐다(`smoke3c/192001`).
- 미확인:
  - 별도 프로세스에서 클라이언트 미러가 받은 세부 외형 값 자체. 로그가 없어 행 거부 경고 0건으로만 판단했다. 값 비교는 같은 프로세스 ENet 테스트로 확인했다.
  - 전체 `tools/check.sh`, 본편 생성 화면, 렌더.
- 3D에서 이어 할 일:
  - 생성 화면에서 `SurvivorLook.from_values` 결과를 `request_create_character(name, appearance, traits, look)`에 넘긴다.
  - 표시는 `ClientCharacterState.look(id)`가 비어 있지 않으면 `SurvivorParts.apply(SurvivorLook.to_values(look))`, 비어 있으면 13칸으로 한다.
  - `character_changed` 신호로 다시 적용한다.

### 2026-12-16 C안 3D 생성 화면과 월드 표시 연결 (Claude)

- 지시: 조정자는 "남녀 프리셋, 부분 확대와 회전, 분류별 26 수치와 성별에 맞는 외모·시작 의상·장신구 선택, 무작위와 초기화, 정면 호흡, 한글 조작"과 "외형 선택이 아이템을 지급하지 않게 하고 서버 규칙·프로토콜과 GLB·Blender·셰이더는 변경하지 마라"를 지시했다. 사용자는 "정면을 보고 차분히 서서 호흡만 작게"라고 했다.
- 정한 것:
  - 생성 화면은 생존자 외형이 기본이고, 간단 외형(13칸)은 버튼으로 남긴다.
  - 무작위와 초기화는 지금 성별에만 적용한다.
  - 패널은 창 폭에 맞춰 0.6배까지 줄인다.
  - 사망한 세부 외형 모델은 재질 덧씌우기로 어둡게 한다.
  - 이름표 높이는 1.80 m × 배율로 정한다.
  - docs/09 §14.24 "세부 외형 본편 연결", docs/15 §44 L3D-01~07에 적었다.
- 바꾼 파일:
  - scripts/presentation/: character_creation_model.gd, character_creation_preview.gd, character_creation_screen.gd, survivor_parts.gd, client_view.gd, survivor_look_labels.gd(새 파일)
  - scenes/ui/character_creation_screen.tscn
  - 테스트: tests/unit/survivor_creation_model_test.gd(새 파일), tests/integration/survivor_creation_test.gd(새 파일)
  - 기존 테스트 3개의 신호 인자를 4개로 바꾸고 13칸 모드로 고정했다: character_creation_screen_test.gd, trait_view_test.gd, tests/capture_character_creation.gd
  - tests/test_tiers.cfg
  - 창 캡처 도구: tests/capture_survivor_creation.gd, tests/capture_survivor_ingame.gd
- 3E로 넘길 것(입장 뒤 옷 교체와 소유권):
  - 지금 의상은 외형 문서의 일부일 뿐이다. 인벤토리와 장비 칸에 연결되지 않고, 행도 생성할 때와 다음 캐릭터를 만들 때만 나간다.
  - 필요한 일:
    - 의상 ID와 아이템 정의의 대응표.
    - 서버의 "옷 갈아입기" 의도와 그 검증(소지 여부, 거리·상태).
    - 세부 외형 행을 다시 보내는 메시지. 프로토콜을 올려야 한다.
    - 저장과 소유권 정책. 시작 의상을 줄지 정해야 한다(L3B-06, L3D-07).

### 2026-12-16 3D 생성 화면 실물 검토와 후드 목선 수정

- 사용자 지시 “모델은 너가 만들고 작업은 cloude 시켜”, “다음 진행해”. Claude의 본편 연결을 확인하고 Codex가 남녀 모델을 수정했다. 3D 실행 사본의 스크립트·장면·테스트 55개가 일치했다. 3d_reg1과 3d_reg2 합계 259건 통과. 두 창 캡처의 입력이 달라 여성 후드 색, 남성 모자·가방이 다르다. 별도 프로세스에서 같은 생성 화면 입력으로 다시 확인해야 한다.
- 여성 얼굴 확대에서 목을 뚫는 두 조각을 찾았다. tools/blender/survivor_wardrobe.py에서 기존 후드의 끈 두 개를 연결 성분별로 제거하고 새 후드 끈은 유지했다. tools/blender/verify_survivor_parts.py의 목선 정점 검사가 수정 전 실패, 수정 후 남녀 모두 통과했다. parts_female.glb 및 parts_male.glb를 다시 내보냈다. 출력 메시 중 후드 상의와 해당 어깨끈 데이터만 바뀌었다.
- Blender 5.3의 서기·걷기·달리기·웅크린 이동 검사 통과. Godot 4.7.2 사본에서 수정 후 survivor_parts, survivor_creation, survivor_creation_model 24건 통과. build/parts/creation3d/collar/new-female_face.png에서 목선 돌출이 사라졌고 모자 그림자가 눈 위에 점무늬로 보인다. 그림 승인은 사용자에게 맡긴다. 전체 check.sh 및 입장 후 의상 교체는 미확인이다.

### 2026-12-16 C안 3D 남은 검증과 미리보기 조명 보완 (Claude)

- 지시: 조정자는 "얼굴 확대 조명과 프레이밍을 보완해라. 눈과 얼굴은 읽히고 입체감은 남기고 확대 시 모자 챙까지 여유 있게 보이도록"과 "--character-name 또는 --character-look 없이 ... 화면 위젯으로 남녀를 각각 생성→실제 만들기 버튼→월드 표시→서버 저장·재시작→재접속까지 실제 확인"을 지시했다.
- 미리보기 조명:
  - 눈 위의 검은 격자는 그림자 거리 기본값(100 m) 때문에 생긴 큰 그림자 텍셀이었다. 6 m 직교 방식으로 바꿔 없앴다.
  - 남은 점무늬는 모자 챙 그림자의 경계가 눈 밑을 지나며 생긴 부드러운 그림자 표본 노이즈였다.
    - 그림자를 끄면 사라지는 것으로 확인했다.
    - normal bias를 키워도 그대로였다.
    - 태양 크기를 키우면 얼굴 전체로 번졌다.
    - 그래서 주광을 −35°에서 −20°로 낮췄다.
  - 정면 보조광(그림자 없음, 0.45)을 넣었다.
  - 얼굴 확대는 폭 0.38 m 기준이다. 전후 사진: build/parts/creation3d/light/compare-face-before-after.png
- 실제 흐름: build/parts/creation3d/uiflow/run_uiflow.sh, 결과는 uiflow/1797421360/
  - 여성은 긴 머리, 후드(기본 황토색), 등산 모자, 키 0.4, 허리 −0.2, 골반 0.3으로 만들었다.
  - 남성은 재킷과 티셔츠, 덥수룩한 수염, 백팩, 어깨 0.3, 근육 0.4, 턱 0.4로 만들었다.
  - 미리보기, 입장, 재접속에서 받은 값과 월드 모델 값이 모두 46/46으로 같고, 보이는 부품도 같다.
  - 서버 저장 파일의 look은 보낸 문서와 같고, 13칸 성별도 일치한다. 재시작한 서버에 재접속해도 같다.
- 바꾼 파일: scripts/presentation/character_creation_preview.gd, tests/capture_survivor_ingame.gd(재작성), tests/integration/survivor_creation_test.gd(keep_aspect 단언), docs/09
- 3E 시작 복장 정책은 사용자 결정을 기다리는 중이다. 의상 지급, 교체, 서버 규칙은 건드리지 않았다.

### 2026-12-16 3D 실접속 검토와 여성 후드 오른쪽 소매

- “모델은 너가 만들고 작업은 cloude 시켜”, “다음 진행해”. 조정자가 uiflow/1797421360의 생성·입장·재접속 JSONL과 격리한 서버의 실제 플레이어 파일을 대조했다. 남녀 각각 46개 값과 성별이 일치했다. 여성이 보이는 부품 14개, 남성이 11개로 각각 유지됐다. 미리보기 조명 전후 비교와 작은 창의 챙·눈도 확인했다. 별도 프로세스 촬영은 아래 소매 수정 전이다.
- 여성 후드의 오른쪽 손목이 소매를 뚫는 현상을 Blender에서 재현했다. verify_survivor_parts.py에서 손목 연결부 중 소매에 가려져야 하는 구역을 검사한다. 수정 전 idle 첫 자세에서 실패했다. survivor_wardrobe.py에서 오른쪽 소매 앞에 최대 12mm, 아래에 최대 5mm 여유를 주고 parts_female.glb만 다시 내보냈다.
- 수정 후 Blender 검사 통과. build/parts/creation3d/wrist/probe.py에서 여성 손목 안쪽과 후드 소매의 교차를 확인했다. 복합 체형 세 가지씩 서기 299·걷기 38·달리기 25·웅크린 이동 35개 키 합계 1191개 중 검사 대상 교차 0개. 다른 장갑이나 모든 체형 조합을 검사한 수치는 아니다. Godot 4.7.2 실제 생성 화면 재촬영에서 살색 선이 보이지 않는다(wrist/new-female.png). 입장 후 옷 교체와 지급 정책은 미결정이다.

### 2026-12-16 3D 최종 검사 (Claude, 3E-1과 별도 기록)

- 지시: “모델은 너가 만들고 작업은 cloude 시켜”, “다음 진행해”. 검사 범위는 최신 조명과 오른쪽 소매 수정본의 실제 생성·입장·재접속, 그리고 같은 검증본에서 돌린 전체 check.sh다.
- 검증본(build/parts/test) 대조(build/parts/creation3d/final3d/copy_compare.txt):
  - 작업 폴더의 추적·미추적 파일 3681개를 sha256으로 비교했다.
  - 처음 상태: 사본에 art/loop·art/samples·art/survivor_rig·tools/blender 390개가 없었고, 임시 촬영 스크립트 tests/*.gd 76개가 남아 있었다.
  - art/loop가 없으면 art_loop_test가 실패한다. 빠진 파일은 복사했다. 임시 스크립트는 build/parts/test_extras_moved_1797/로 옮겼다(MOVED.txt, 되돌릴 수 있음).
  - 검사 뒤 남은 차이는 두 가지다.
    - 줄 끝(CRLF/LF)만 다른 .import 709개. CR을 빼면 내용이 같다.
    - Godot가 만든 .uid 7개와 .import 2개. art/samples/skills_traits에는 .gdignore가 없어 Godot가 PNG를 불러온다.
  - parts_female.glb를 포함한 모델·코드·장면·테스트는 모두 같았다.
- 실제 흐름: build/parts/creation3d/uiflow/1797422705/
  - 격리 저장소는 user://smoke_saves/uiflow_1797422705이다.
  - 남녀 모두 미리보기, 입장 후 받은 값, 월드 모델, 재접속 후 받은 값, 재접속 월드가 46/46 일치했다. 보이는 부품은 여성 14개, 남성 11개다.
  - 저장 파일의 look은 보낸 문서와 같았다(player_002913, player_002915).
  - 모든 프로세스가 exit=0으로 끝났고, RESULT ok=true 4건, 로그 오류는 0건이다.
  - 손목 사진:
    - wrist-female-entered-front-zoom.png: 월드 근접, 좌우 손목
    - compare-female-right-wrist-before-after.png: 수정 전 1797421360의 살색 선이 수정 후 사라졌다.
  - 비교 사진: compare-{female,male}-screen-vs-world.png
- 전체 check.sh(검증본, Godot 4.7.2): 원본 로그는 build/parts/creation3d/final3d/check_full.log이다.
  - selftest PASS 24
  - [test] RESULT: 2036 passed, 0 failed, 2036 total
  - smoke PASS 7(server, client_offline, mp_client_a, mp_client_b, mp_server, mp_server_two_joins, mp_server_two_characters)
  - [check] all checks passed, exit=0
  - SCRIPT ERROR 0, resources still in use 0
- 미확인:
  - 손목 사진은 서 있는 자세의 정면만 찍었다. 걷기·달리기 손목은 Blender 검사 결과에 기댄다.
  - 작업 폴더 자체에서는 check.sh를 돌리지 않았다(검증본과 내용이 같다).
  - 그림 승인은 사용자가 한다.

### 2026-12-16 C안 3E-1 기본 복장 보존과 추가 옷 소유권·저장 (Claude)

- 사용자 결정(조정자 경유): “시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체”. “모델은 너가 만들고 작업은 cloude 시켜”.
- 정한 것:
  - 시작 의상은 `CharacterProfile.look` 그대로 두고 바꾸지 않는다. 아이템도 칸도 쓰지 않는다.
  - 추가 착용은 부위별로 자기 인벤토리에 든 실제 item_instance_id를 참조한다(`WardrobeService`, 시스템 id wardrobe).
  - 아이템 `wear_*` 25개와 `WearableDefinition` 25개는 12개 부위 의류 선택지마다 하나씩이다. 보너스·무게는 없고 루트 표·맵 배치는 그대로다.
  - 재킷은 티셔츠 위에만 입는다. 다른 상의를 입으면 입은 재킷은 같이 벗고 기본 재킷은 가린다. 벗으면 원래대로 돌아온다.
  - 착용 아이템이 인벤토리를 떠나면 어떤 거래든 즉시 벗고, 다시 주워도 저절로 입지 않는다.
  - 새 캐릭터는 아무것도 입지 않는다. 사망 시 소지품은 기존 규칙대로 한 번 떨어진다.
  - 저장: players/<id>.json의 systems.wardrobe {schema_version 1, character_generation, worn}. 입은 게 없으면 조각이 없다. 플레이어 파일 v5와 프로토콜 30은 유지한다.
  - 잘못된 참조는 버리고, 아이템을 만들거나 복제하지 않는다.
- 바꾼 파일:
  - 새 파일: scripts/domain/player/wardrobe/(wearable_definition, wearable_catalog, wardrobe_service), resources/definitions/wearables/ 25개, resources/definitions/items/wear_*.tres 25개, tests/unit/wardrobe_test.gd
  - 수정: composition_config.gd(wearables), server_composition.gd(등록·연결), tests/unit/server_system_seam_test.gd(시스템 순서), tests/test_tiers.cfg, docs/09 §14.24, docs/15(L3A-08·L3B-06·L3D-07 해결, §45 L3E-01~08)
- 3E-2로 남긴 것:
  - 착용 의도 RPC와 표시 외형 복제(다른 사람에게는 지금 기본 외형만 보임)
  - 생성·인벤토리 UI
  - 실제 획득 경로(루트·상점)
- 다음 단계에서 쓸 API: `WardrobeService.try_wear(player_id, item_instance_id)`, `try_take_off(player_id, slot)`, `try_restore_start(player_id)`, `worn_items(player_id)`, `display_look(player_id)`. 이벤트는 `wearable_worn`과 `wearables_removed`이고, 둘 다 look을 포함한다.
- 3E-1 검사(검증본, Godot 4.7.2):
  - wardrobe_test는 12/0, server_system_seam·compile·test_tiers 포함 묶음은 23/1 → 수정 후 통과.
  - 전체 run_tests.sh는 2047 passed, 1 failed, 2048 total, exit=1이다. SCRIPT ERROR 0, resources still in use 0.
  - 실패는 ground_transfer_presentation_test::test_each_catalog_definition_has_an_imported_single_surface_item_mesh 하나다. wear_* 25개에 assets/models/style_a/items/<id>.glb가 없다. 로그는 Temp/zss-parts-probe/final/3e1_full.log.
  - 조정자 결정(2026-12-16): “A로 진행한다 ... 조정자인 내가 wear_* 25개 바닥용 GLB를 직접 제작한다. 정식 아이템 카탈로그와 validate_against 및 기존 검사를 유지해라”. 모델이 들어온 뒤의 전체 검사는 조정자가 맡는다.

### 2026-12-16 3E-1 바닥에 놓인 의류와 장신구

- 사용자 지시 “모델은 너가 만들고 작업은 cloude 시켜”, “시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체”. Claude가 등록한 25개 정의를 유지하고 Codex가 실제로 얻거나 버릴 수 있는 물건의 바닥용 GLB를 제작했다. 시작 복장의 복제본을 만들지 않는다.
- tools/blender/build_wear_items.py를 프로젝트 루트에서 Blender 5.3 백그라운드로 실행한다. parts_male.glb의 소품을 분리해서 바닥에 맞추고, 접은 상·하의 5종과 두 켤레 신발, 반장갑은 새로 만들었다. 모델은 assets/models/style_a/items/wear_*.glb와 .import에 둔다. art/samples/assets_style_a_items/05_wearables.png는 확인을 위해 크기를 칸에 맞춘 Blender 렌더다. 아이템의 고정색과 실제 착용할 때의 기본 복장 색은 다를 수 있다.
- 25개를 다시 읽어 단일 메시·재질·정점색, 바닥 원점과 크기를 확인했다. Godot 검증본의 GLB와 import 50개 해시가 일치한다. ground_transfer_presentation_test의 기존 카탈로그 검사 494개 단언을 포함해 wardrobe, ground_transfer_presentation, server_system_seam, compile, test_tiers 총 37건 통과·실패 0건이다. 로그는 build/parts/wear/regression.log다. 3D 전체 2036/0, 3E-1 모델 추가 전 전체 2047/1과 구분한다. 모델 추가 후 전체 검사와 실제 게임에서 획득·착용은 아직 미확인이다.

### 2026-12-16 C안 3E-2 착용 요청·복제·UI·획득 경로 (Claude)

- 사용자 결정(조정자 경유): “모델은 너가 만들고 작업은 cloude 시켜”, “시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체”.
- 정한 것(임시 값은 docs/15 §45 L3E-09~12, 설계는 docs/09 §14.24 "추가 착용(C안 3E-2)"):
  - 프로토콜 31(이 브랜치의 30에서 한 번). `CharacterNetModule`에 `_rpc_request_wardrobe`(wear/take_off/restore_start)와 `_rpc_wardrobe_result`를 추가했다. 행위자는 보낸 peer다. 모양·빈도(초당 4, 몰아서 6) 확인 뒤 3E-1 `WardrobeService` 규칙을 그대로 쓴다. 받아들인 요청마다 저장한다.
  - 행의 look은 상세 외형 캐릭터만 `display_look`이다. 본인 행에만 "worn"{부위: 인스턴스 id}을 붙인다. `WardrobeService.worn_changed`(입기·벗기·복원·자동 해제) 때만, 접속 중인 사람의 행만 다시 보낸다. 13칸 캐릭터의 행은 그대로다.
  - 키 `[` 입기·벗기(커서의 묶음, 입은 것이면 벗기), `]` 기본 복장으로. 글자 키는 모두 쓰여 있다. 소지품 목록에 " [착용 중]"과 키 안내 한 줄, 서버 답은 한국어 결과 줄에 나온다. 옷이 아니거나 고른 것이 없으면 보내지 않는다.
  - 루트: 새 하위 표 `wear_household`(25개 각 1, 수량 1)를 `dev_house`·`dev_store` 하위 표에 가중치 1로 더했다. 기존 가중치·항목·다른 표·이미 만든 보관함·시작 지급은 그대로다. 한 번 굴릴 때 대략 주거지 1/32.5, 가게 1/47이다.
- 바꾼 파일:
  - 수정: scripts/domain/player/wardrobe/wardrobe_service.gd(worn_changed), scripts/domain/player/character_settings.gd, scripts/services/multiplayer/character_net_module.gd, client_character_state.gd, scripts/core/build_info.gd(31), scripts/presentation/(client_presentation_settings, key_binding_catalog, client_input_actions, client_presentation_formatter, client_view).gd, resources/definitions/loot_tables/dev_house.tres·dev_store.tres, 프로토콜 검사 14개 테스트, tests/unit/trade_presentation_test.gd(키 수 36), tests/test_tiers.cfg, docs/09·15
  - 새 파일: resources/definitions/loot_tables/wear_household.tres, tests/integration/wardrobe_net_test.gd, tests/integration/wardrobe_view_test.gd, tests/unit/wardrobe_presentation_test.gd, tests/capture_wardrobe_seed.gd, tests/capture_wardrobe_ingame.gd
- 검사(검증본 build/parts/test, sync 후 sha256 불일치 0, 로그 Temp/zss-parts-probe/final/3e2_*.log):
  - t1: wardrobe·key_binding_catalog·client_presentation 42/0.
  - t2: 관련 17개 162/1. 실패는 trade_presentation의 키 수(34→36)였고, 고친 뒤 t3에서 통과했다.
  - t3·t4: wardrobe_net 6건 중 4건이 처음에 실패했다. 서버가 바로 만든 바닥 아이템은 클라이언트에 복제되지 않는다. 시험을 보관함에 넣고 꺼내는 실제 경로로 고쳐 통과했다. 키 안내가 "BracketLeft"로 나와 설정 화면의 짧은 이름 "["로 고쳤다.
  - t5: wardrobe_view·wardrobe_presentation·test_tiers·client_presentation 29/0.
- 실제 창 촬영: `GODOT=<console exe> bash build/parts/wardrobe3e2/run_wardrobe.sh`.
  - 절차: 시드 저장 → 실제 헤드리스 서버 → 1600x900 실제 창이 InputMap 키 이벤트로 커서·`[`·`]`를 누른다 → 서버 저장을 다시 읽는다.
  - 결과 폴더: build/parts/wardrobe3e2/1797430649/. seed·window·server 모두 exit 0, 오류 줄 0, `[capture-wardrobe] RESULT ok=true`.
  - 단계: 1 before(후드·등산 모자) → 2 야구 모자 → 3 선글라스 → 4 후드 위 재킷 거부("입기 거부: 재킷은 티셔츠 위에만 입을 수 있습니다") → 5 티셔츠+재킷 → 6 `]` 복원. 각 단계에서 HUD 표시 수와 서버 worn이 맞았다. 모델 값은 받은 look과 같았고, 복원한 look은 시작과 같았다. 저장에는 wardrobe 조각이 없고 outfit은 그대로다.
  - 처음 실행(1797430243)은 서버 준비(NPC 집 생성 약 3분) 때문에 timeout 300에 서버가 강제 종료되어 종료 오류가 남았다. 창 쪽 결과는 같았다. 시간을 늘려 다시 돌린 것이 위 결과다.
- 전체 검사(검증본, 최종 상태, 로그 Temp/zss-parts-probe/final/3e2_full.log):
  - [test] RESULT: 2057 passed, 0 failed, 2057 total
  - smoke PASS 7(server, client_offline, mp_client_a, mp_client_b, mp_server, mp_server_two_joins, mp_server_two_characters)
  - [check] all checks passed, exit=0. SCRIPT ERROR 0, resources still in use 0, ERROR 줄 0.
  - 이 메모 갱신은 전체 검사 뒤다(문서만 바뀌었다).
- 미확인:
  - 실제 맵에서 걸어가 집·가게 보관함을 뒤져 옷을 얻는 것은 창에서 해 보지 않았다. 대신 ENet 시험에서 `wear_household` 보관함을 썼고, 단위 시험에서 25종이 모두 나오는지 확인했다.
  - 두 번째 실제 창에서 상대 모습을 찍지 않았다. 상대 쪽 표시는 ENet 시험의 미러 값과 실제 클라이언트 세션 시험으로 확인했다.
  - 키 안내 "[[]"·"[]]"는 괄호가 겹쳐 보인다. 재미와 그림 판단, 확률 확정은 사용자가 한다.

## 2026-12-17 3E-2 후속: 옷 키 안내와 실제 생성 옷 흐름

- 지시: “모델은 너가 만들고 작업은 cloude 시켜”, “시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체”. 이번 지시는 키 안내의 겹괄호를 없애고, 바꾼 키를 보여 주고, 실제로 생성된 옷으로 흐름 전체를 확인하는 것이다.
- 바꾼 것(소스는 키 안내와 시험만):
  - `ClientPresentationFormatter.wardrobe_hint_line`: "옷: 입기·벗기 [[] 기본 복장으로 []]" → "옷: 입기·벗기 [ 키 / 기본 복장 ] 키". 기본 키가 대괄호라 다시 괄호로 감싸면 겹쳐 보여서, 키 이름만 쓰고 뒤에 "키"를 붙였다. 키 이름은 설정 화면과 같은 `KeyBindingCatalog.key_label`이라 바꾼 키도 그대로 나온다(F6 → "F6", 마침표 → "."). 한 줄 30자 이하.
  - `client_view.gd`: 소지품 칸의 갱신 서명에 두 옷 키를 넣고, `UserSettingsController.changed`에 소지품 칸 갱신을 연결했다. 그래서 설정에서 키를 바꾸면 상태 변화 없이도 안내가 바로 바뀐다. 다른 키 안내와 기본 바인딩은 그대로다.
  - 시험: `wardrobe_presentation_test`(기본 키 문구, 겹괄호 없음, 바꾼 키 F6·".", 30자 이하, 옷이 없으면 빈 줄, 입은 것만 있으면 표시), `wardrobe_view_test`(실제 세션에서 `try_bind_key("wear_toggle_key", F6)` 직후 안내가 "F6 키"로 바뀌고, 실제 F6 키 이벤트로 모자를 입고, 기본 키로 되돌리면 안내도 돌아온다. 공유 InputMap은 after_each에서 되돌린다).
  - docs/09 §14.24의 안내 문구를 고쳤다.
- 실제 흐름(임시 스크립트와 결과는 모두 C:/Users/박서준/AppData/Local/Temp/zss-parts-probe/3e2b/, 검증본 build/parts/test에서 실행):
  - 새 격리 저장 `user://smoke_saves/wardrobe_real_<시각>`에서 실제 서버를 먼저 10초 켜 기본 맵(dev_empty_world)의 집·가게와 보관함을 만들었다(117개 dev_house, 4개 dev_store).
  - 탐색 스크립트(`wardrobe_real_seed.gd`)는 아무것도 넣지 않는다. 아직 열지 않은 보관함마다 서버가 첫 수색 때 쓰는 것과 같은 씨앗으로 `LootRoller.roll`을 읽기만 해서, `dev_house → wear_household` 경로로 옷이 나올 곳을 찾았다. 그리고 같은 방에서 보관함까지 막힘없이 걸어갈 수 있는 자리에 두 캐릭터를 두었다. 확률·권한·맵·규칙은 바꾸지 않았다.
  - 최종 실행 1797434760: procedural 집 `gen_p57_n61_6`의 나무 상자 container_002763. 실제로 열었을 때 내용은 예측대로 탄산음료와 목도리였다. 플레이어 창이 실제 키 이벤트로 W로 걷고(0.70m까지) H로 열고(수색 1.5초) J/K로 커서를 옮겨 U로 꺼내고 H로 닫은 뒤, Z/X로 고르고 "["로 입고 "]"로 되돌렸다. HUD는 "> 목도리 x1 [착용 중]"과 "옷: 입기·벗기 [ 키 / 기본 복장 ] 키"를 보였다. 결과 줄은 "옷을 입었습니다" → "기본 복장으로 되돌렸습니다"였다. 모델 값은 받은 look과 같았다.
  - 관전자 창(별도 프로세스, 같은 서버)은 목도리가 생기고 사라지는 것을 찍었다(w1/w2/w3). 관전자가 받은 행에는 worn 정보가 비어 있었고, 꺼낸 아이템 ID(item_013082)나 "item_" 문자열이 전혀 없었다.
  - 플레이어 카메라 방향은 마우스 시점처럼 `_yaw` 값으로만 맞췄다. 그 밖의 조작은 모두 실제 키 이벤트다.
  - 앞선 두 번(1797434129, 1797434402)도 플레이어 흐름은 통과했다. 첫 번째는 시작 모자와 같은 등산 모자가 나와 관전자에게 변화가 보이지 않았다. 두 번째는 티셔츠로 성공했지만, 플레이어가 집 바깥벽 너머 1.6m에서 보관함을 열었고 관전자 시야도 벽에 가렸다. 그래서 같은 방에서 걷는 자리로 바꿨다.
- 발견(고치지 않음, 범위 밖):
  - 보관함은 벽 너머에서도 열린다. 두 번째 실행에서 집 바깥벽 밖 1.6m에 선 플레이어가 안쪽 나무 상자를 열고 꺼냈다. 서버의 수색 거리 검사는 벽(시야)을 보지 않는 것으로 보인다. 의도인지는 사용자가 정한다.
  - 관전자 창 전체 화면에서는 상대가 작고 집 벽에 일부 가려 변화가 잘 보이지 않는다. 변화는 관전자 쪽 근접 사진에서 보인다.
- 미확인: 집이 아닌 가게(dev_store) 보관함에서 나온 옷은 이번 실제 흐름에 쓰지 않았다(4개뿐이라 옷이 나온 곳이 없었다). 메모리 때문에 헤드리스로 돌릴 필요는 없었다(창 두 개 동시 실행). 재미와 그림 판단은 사용자가 한다.

### 2026-12-17 3E-2 조정자 검토

- 사용자 결정 “시작 복장은 기본으로 보관하고, 추가로 획득한 옷만 아이템으로 교체”를 기준으로 확인했다. 검증본에서 생성된 새 스크립트 UID 16개를 중복 검사 후 작업 폴더에 반영했다. 변경·추가된 assets, scripts, scenes, tests, resources, tools 파일 271개는 검증본과 SHA-256이 모두 같다.
- 전체 검사 로그에서 2057건 통과, 실패 0건, 스모크 7건 통과, 종료 코드 0을 확인했다. 플레이어 HUD와 관전자 근접 사진 및 기록에서 목도리 착용과 복원을 확인했다. 해당 사진과 로그 사본은 build/parts/wardrobe3e2/1797434760에 보관했다.
- 벽 너머 보관함 접근은 docs/15 P3-061의 거리 검사와 일치한다. 이번에는 상호작용 규칙을 바꾸지 않았다.

## 2026-12-17 C안 4단계 생존 중 외형 변화 모델

- 사용자 “진행해”, “게임 속 생존 시간에 따라 조금씩 자라고, 다듬으면 원래 길이로 복원”, “먼지와 흙은 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐”. “모델은 너가 만들고 작업은 cloude 시켜”에 따라 Codex가 모델과 재질을 제작하고 Claude가 게임 연동과 검사를 맡는다.
- tools/blender/build_survivor_parts.py, survivor_shapes.py, verify_survivor_parts.py, 남녀 parts GLB, scripts/presentation/survivor_detail.gdshader. 기존 메시의 스타일에 따라 성장 키를 따로 추가하고 옷과 피부의 공통 기준 좌표로 부위별 자국을 그린다. 피부에는 가는 상처, 천에는 스며든 얼룩을 표시한다. 상세 피격점 정보가 없어 10개 신체 부위별 대표 위치를 쓴다. 현재 좌표가 XY라 앞뒤에 같은 자국이 비칠 수 있다. 먼지와 흙은 현재 보이는 표면에만 표현한다.
- Blender 5.3 백그라운드 검사에서 기본·최대 길이의 긴 머리와 후드·등산 모자·안깃의 간섭을 대기·걷기·달리기·웅크린 이동별로 세 시점씩 확인했다. 초기 최대 성장 렌더에서 이마 틈을 발견해 남성 204개, 여성 283개 경계 정점을 고정하고 확대 재촬영했다. 기존 GLB의 메시·애니메이션 데이터 비교 남성 5445건, 여성 5401건 일치, 텍스처 각 10개 일치. 새 기준 좌표는 각 10개 메시, 성장 키는 남성 5개·여성 2개다.
- 검증본과 작업 폴더의 변경 파일 6개 해시 일치. Godot 4.7.2 검증본에서 survivor_creation_model_test 6건 통과. build/parts/stage4의 verify5.log, import5.log, female-fixed-long.png, male-final.png 참고. 임시 preview4.gd에서 강제로 상태를 지정한 재질과 변형 검토다. 이 시점에는 본편 연결, 시간 경과, 조작, 저장, 네트워크 및 전체 검사가 남아 있다.

## 2026-12-17 C안 4단계 본편 연결(Claude)

- 사용자 결정: “게임 속 생존 시간에 따라 조금씩 자라고, 다듬으면 원래 길이로 복원”, “먼지와 흙은 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐”, “모델은 너가 만들고 작업은 cloude 시켜”.
- 서버: GroomingService(scripts/domain/player/grooming/)가 상세 외형이 있고 살아서 접속 중인 생존자에게만 게임 시간을 정수 ms로 쌓는다. 머리·수염(남성만)·먼지와 흙은 상한에서 멈추고, 죽음·미접속 중에는 늘지 않으며 다음 캐릭터는 깨끗하게 시작한다. 혈흔은 기존 survival wounds에서 실제 지혈된 순간부터 마르기 시작하고 다시 출혈하면 진해진다. 상처·감염·판정·물리는 바꾸지 않는다.
- 저장: 선택 조각 systems.grooming {schema_version 1, character_generation, hair_ms, beard_ms, soil_ms, blood{부위: 지혈 후 ms}}. 깨끗하면 저장하지 않고, 옛 파일은 깨끗한 상태로 읽는다. 다른 세대 조각은 경고 후 버린다.
- 다듬기(; 키)는 머리·수염만, 씻기(' 키)는 먼지와 흙만 지운다. 자원 소비·아이템·치료 효과 없음. 서버가 소유·상태·행동 가능 여부·요청 간격(설정 grooming_cooldown_sec, 기본 1초)을 검사한다.
- 네트워크: 프로토콜 32. 캐릭터 행에 보이는 단계만(머리·수염 0~20, 먼지 0~10, 10부위 자국 -2/-1/0/1~4/5) 넣는다. 상처 원본, source_id, severity, 감염, 수치는 보내지 않는다. 단계가 바뀔 때만 다시 보낸다.
- 화면: survivor_parts.gd가 hair_growth/beard_growth 키와 crop trim(1→0.35), 수염 없는 남성의 stubble(-1→1), 모자·마스크 가림을 처리하고 survivor_detail 셰이더의 wear_surface·soil·marks를 채운다. 변화가 없으면 예전 재질을 그대로 쓴다.
- 임시 수치(docs/15 §46 L4-01~09): 머리 30일, 수염 14일, 먼지 3일, 혈흔 6시간(모두 게임 시간), 간격 1초, 키 ; 와 '.
- 검사: grooming_service_test 7건, survivor_grooming_parts_test, grooming_net_test 6건(ENet 2인) 통과. 실제 창 촬영은 build/parts/grooming4/1797447861(남녀 각 9단계, 검증본 설정만 시간 가속, 격리 저장소 smoke_saves/grooming_1797447861).

## 2026-12-17 C안 4단계 후속: 지혈 순간의 혈흔과 다듬기 문구(Claude)

- 조정자 검토에서 찾은 결함: 혈흔을 다음 틱에 이전 틱 출혈 부위와 비교해 만들었다. 지혈 뒤 다음 틱 전에 저장·퇴장·재시작하거나, 부상과 지혈이 한 틱 안에 일어나거나, 접속 직후 첫 틱 전에 지혈하면 혈흔이 사라졌다. 사용자 “먼지와 흙은 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐”.
- 수정: SurvivalService.stop_bleeding이 성공하면 내부 신호 bleeding_stopped(player_id, body_part)를 보낸다(상처 세부 없음). GroomingService.on_bleeding_stopped는 그 부위에 출혈 상처가 더 없을 때 신선한 혈흔(0 ms)을 바로 만들고, 다음 틱부터 달력 시간대로 옅어진다. 틱 비교 방식(bleeding, bleeding_known)은 없앴다. 출혈 중에는 상처가 낫지 않으므로 출혈이 멎는 경로는 stop_bleeding 하나다.
- 문구: 다듬기 결과는 성별과 상관없이 “원래 길이로 다듬었습니다”, 키 설정 이름은 “원래 길이로 다듬기”.
- 수정 전 재현은 build/parts/stage4/followup_red.log에 있다. 3개 파일의 테스트 4건에서 단언 16개가 실패했다. 생존 규칙·치료 효과·RPC·프로토콜 32·설정값·공개 범위는 그대로다.

### 2026-12-17 4단계 조정자 검토와 혈흔 앞뒤 구분

- 4단계 첫 검증본의 check.sh 로그 2074건 통과, 실패 0건, 스모크 7건 통과, 종료 0. build/parts/grooming4/1797447861에 사본 보관. 촬영 기록 남녀 각 9단계의 look과 wear가 모두 모델과 일치했다. 첫 장은 접속 뒤 이미 조금 자란 시점이다. 씻었을 때 오염 단계만 0이 되고 혈흔은 남았으며 다듬었을 때 머리와 수염이 0이었다.
- 평면 기준의 자국이 가슴과 등에 함께 찍히는 현상을 재현하고 수정했다. build_survivor_parts.py에서 불투명한 부품에 한해 COLOR_0의 네 번째 채널에 원래 자세의 깊이를 넣었다. survivor_detail.gdshader에서 신체 부위마다 반대쪽에서 자국을 지우며 먼지는 유지한다. verify_survivor_parts.py는 깊이와 불투명 재질을 검증하고 build_wear_items.py는 바닥 소품에 원래 RGB만 쓴다.
- Blender에서 남녀 모델 검증과 별도 폴더의 바닥 소품 25개 재생성 검사를 통과했다. 바닥 소품 원본은 변경하지 않았다. Godot 4.7.2 관련 3개 파일 22건 통과. build/parts/stage4/back0.png에서 재현, back1.png와 front1.png에서 수정 확인. female-back.png, female-front.png는 긴소매·장갑·운동화에 달리기 자세다. 이 비교는 임시 side.gd로 10부위에 같은 출혈 단계를 적용한 검토 화면이다. 검증본과 작업 폴더의 코드와 에셋 등 281개 파일 해시 일치. 지혈과 다음 틱 사이에 저장·종료할 때의 동작은 별도 검증한다.

### 2026-12-17 4단계 지혈 직후 저장 최종 확인

- 사용자 “먼지와 흙은 씻으면 사라지고 혈흔은 지혈 후 점차 옅어짐”. 지혈한 부위의 마지막 출혈이 멎는 순간부터 기록한다. 같은 틱에 부상을 입고 지혈한 뒤 바로 퇴장한 플레이어의 저장 파일에서 left_arm이 0ms였다. 다른 프로세스로 불러와도 0ms와 혈흔 4단계가 유지됐다. 재접속 후 0.1초씩 600회 진행하자 게임 시간으로 1,440,000ms가 됐다. 이 시점은 첫 단계 안이다. 이후 단계는 자동 검사로 확인했다.
- build/parts/grooming4/stopprobe의 save-1797452031.log, load-1797452031.log와 followup_*.log를 대조했다. 수정 전 실패한 4건 모두 최종 전체 검사에서 통과했다. 관련 43건과 회귀 101건은 전체 검사 수에 중복 합산하지 않았다. 최종 check.sh는 2076건 통과, 실패 0건, 스모크 7건 통과, 종료 0이며 스크립트 오류와 리소스 잔류가 없었다. 작업 폴더에서 변경·추가한 코드, 테스트, 도구, 리소스, 장면, 에셋 282개가 검증본과 SHA-256 기준으로 일치했다. 후속 수정 뒤 남녀 9단계 창 촬영은 반복하지 않았다.

## 2026-12-18 C안 5단계 감염 사망자의 세부 외형과 좀비 재질

- 사용자 “계속 작업해”, “모델은 너가 만들고 작업은 cloude 시켜”. docs/00 ADR-009의 “그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야”, “텍스처만”을 상세 외형에도 적용한다. ADR-011과 ADR-012의 좀비 생성 조건과 소지품 처리를 유지한다. 화면에 보이는 옷과 장신구는 사망 당시 모습만 복사한다.
- 조정자 Codex가 scripts/presentation/survivor_detail.gdshader에서 기존 남녀 GLB의 피부, 눈, 입가, 옷깃과 소매의 재질을 만들었다. 기존 몸과 모발의 형태, 기존 좀비 동작 9개를 쓴다. turned_pattern 0은 생존자, 1~3은 기존 a~c 선택을 따른다. turned_eyes는 눈, turned_scalp는 원래 머리 메시 속 이마만 보정한다. 신체 앞뒤는 4단계 기준 깊이를 쓴다.
- 검증본 Godot 4.7.2에서 build/parts/stage5/portrait.gd로 재질과 동작을 미리 보았다. 첫 렌더에서 이마가 원래 살색으로 남고 피부 얼룩 경계가 격자처럼 보여 색 추출과 무늬를 수정했다. 여자 긴 머리·후드·배낭과 남자 짧은 머리·수염·재킷의 생전 얼굴 PNG는 각각 변경 전후 SHA-256이 같다. 결과는 build/parts/stage5/{female,male}-{before,after,turned}.png 및 female-ash.png, attack-final.png, run-final.png에 있다. 임시 촬영용으로 직접 무늬와 동작을 적용한 재질 확인이다. 첫 단계에서 실제 사망과 외형 인계, 멀티플레이와 저장은 확인하지 않았다.

## 2026-12-18 C안 5b: 시체가 일어남과 이름표(Claude, 조정자)

- 사용자 “1. 시체가 일어나게하고 죽으면 이름표는 얎더지게 2. 그렇게 해”(2는 1~5단계 커밋과 main 병합).
- 좀비 생성이 성공하면 서버가 그 플레이어의 몸을 `body_risen`으로 표시·저장하고 모두에게 알린다. 클라이언트는 그 몸을 그리지 않는다. 이름표는 사망 즉시 숨긴다. 프로토콜 34. docs/15 §47 L5-02 확정, docs/09 “시체가 일어남과 이름표(C안 5b)”.

## 2026-12-18 C안 5단계 본편 연결: 사망 순간의 사진 같은 좀비 외형(Claude)

- 사용자 “계속 작업해”, “모델은 너가 만들고 작업은 cloude 시켜”, “그 캐릭터가 죽으면 그 얼굴 그대로 좀비가 될 예정이야”, “텍스처만”, 신원은 “알아봐도 된다”.
- 결함과 해결: 소지품을 먼저 내려놓고 player_died를 보내서 그 신호에서는 이미 옷이 벗겨져 있었다. SurvivalService에 서버 내부 신호 player_dying을 추가해 소지품 처리 전에 보낸다. WardrobeService는 이때 display_look을 메모리에 얼려 죽은 몸이 기본 옷으로 깜빡이지 않게 하고 다음 캐릭터 때 지운다. ZombieService는 조립에서 주입한 detail_look_source로 그 사본과 GroomingService.visible_document를 읽는다.
- ZombieLook에 detail·wear 선택 키(origin player일 때만, 항상 함께). 저장·복원·와이어 검사(정수만, 크기, 성별, 여성 수염, 단계 범위). 프로토콜 33. 클라이언트는 ClientZombieState.event_arriving으로 zombie_added 전에 외형을 알아 첫 프레임부터 맞는 몸을 만든다.
- ClientView: 같은 남녀 SurvivorParts에 turn_into_zombie(좀비 동작 9개, 모듈형 좀비 보폭). 셰이더 값 turned_pattern 1~3, wear_surface, turned_eyes, turned_scalp(얼굴과 같은 skin_gain), 죽지 않은 러너만 turned_runner. [look, runner, dead] 해시가 바뀔 때만 적용.
- 임시 가정 docs/15 §47 L5-01~06: 죽은 몸은 다음 캐릭터까지 입은 모습 유지(그 옷 아이템은 바닥에 떨어져 같은 자리에 셋이 보임), 시체와 좀비 겹침(기존 동작), 혈흔은 죽는 순간 단계로 고정.
- 테스트: player_zombie_detail_test 8건, player_zombie_detail_net_test 2건(ENet 3인과 headless ClientView). 빨간 검사: 사망 직전 연결을 빼면 2건 실패(build/parts/test 로그 s6/red.log), event_arriving을 빼면 zombie_added 검사 실패(s6/red2.log). 관련 회귀 148건 통과.
- 실제 창(1600x900, 같은 프로세스의 실제 ServerWorld와 ENet, GameBootstrap 관전 클라이언트, 격리 저장 smoke_saves/zombie_detail_*): build/parts/stage5/zombie_detail/20261218-004314(생존·좀비·저장 재시작 뒤 남녀 앞·뒤·얼굴·관전·창, capture.jsonl, compare-*.jpg), 20261218-004444(같은 흐름과 러너 색·쓰러짐·죽음 음영 4단계). 기록에서 같은 부위·같은 크기, 클라이언트 외형이 서버와 같음, 이름표 0, 재시작 뒤 같은 외형을 확인했다. 임시 촬영 스크립트 build/parts/test/probe_zd/capture_zd.gd는 런타임 코드가 아니다.

## 2026-12-22 손 교체와 손목 이음새 (Claude, 조정자)

- 사용자 지시: "손을 바꿔서 진행해". 스캔한 손을 손가락뼈 가중치가 있는 CC0 손으로 바꾸고 장갑 두 종을 다시 맞췄다. 결정, 검사, 남은 한계는 `notes/survivor-hands.md`에 있다. 위쪽 기록의 손목 연장부와 여성 후드 오른쪽 소매 보정은 새 손목으로 대체됐다.
