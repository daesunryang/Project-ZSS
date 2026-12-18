# 2026-12-16 남녀 생존자 1단계 동작 검토

- 사용자 결정은 “C로 가자 단계별로 작업 계획 세워줘”, 1단계부터 진행하는 제안에 “그렇게 진행해”다. 남녀의 인상과 동작을 확인하는 단계다.
- survivor-rig 작업 폴더를 main에서 만들고 people-game-link의 cf93069까지 fast-forward했다. 기존 캐릭터와 시안 원본은 그대로다. 새 GLB는 별도 검토 창에서만 불러온다.
- art/survivor_rig의 두 파일은 survivor-study에서 승인한 Tripo 검토본 복사본이다. assets/models/realpilot/survivors에 새 모델, 가져오기 설정과 Godot이 추출한 2K 맵을 둔다.
- 공통 53개 관절의 계층과 동작 20개를 person_modular에서 옮겼다. A 자세의 팔과 다리를 기존 뼈대에 맞추고 UV 경계를 연결해 관절 가중치를 부드럽게 했다. 대기할 때만 고개와 팔 각도를 조정했다. 몸에 덮인 옷은 고정된 한 벌이며 옷 아래의 교체용 인체는 아직 만들지 않았다.
- 눈꺼풀에 맞춘 별도 양안 표면은 머리뼈를 따른다. 눈썹과 눈 주변 음영, 손과 신발의 굴곡, 피부와 천의 반사를 조정했다. 눈 깜빡임과 시선 제어, 손가락 개별 움직임은 없다. 손은 손목을 따라 움직인다. 모델 높이는 공통 1.8m, 검토 창에서만 여성에게 168/180 배율을 적용한다.
- 체형이나 옷을 바꾸는 기능, 기본 게임의 모델 선택, 저장·네트워크·판정은 변경하지 않았다. 확인 뒤 다음 작업은 옷 안쪽 기본 인체와 교체용 부품, 얼굴·체형 변형을 연결하는 것이다.

## 재현 방법

저장소 루트에서 Blender 5.3 백그라운드 모드와 Godot 4.7.2 Stable을 사용한다. 아래 검사는 순서대로 실행한다.

```bash
blender --background --factory-startup --python-exit-code 1 --python tools/blender/survivor_rig.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/verify_survivor_rig.py
bash tools/run_tests.sh --files=survivor_rig_test,modular_character_presentation_test,modular_zombie_presentation_test,test_tiers_test,project_scripts_compile,character_creation,style_a_actor,zombie_look_test
"$GODOT" --path . --windowed --resolution 1600x900 --script res://tests/capture_survivor_rig.gd
```

숫자 1~4는 대기, 걷기, 달리기, 웅크린 이동이다. F는 얼굴, 좌우 화살표와 드래그는 회전, Space는 멈춤과 재생, Esc는 종료다. ZSS_CAPTURE_PATH에 새 PNG 경로를 지정하면 자동 촬영 후 종료한다.

## 검사와 한계

- glTF Validator에서 각 GLB 오류·경고 0건이다. 각 눈 표면의 UV는 색상에 쓰지 않으나 Godot 접선 생성을 위해 남겼다. 검증기에 미사용 UV 정보가 1건씩 표시된다.
- Blender에서 두 GLB의 가중치와 턱·눈 연결, 40개 동작의 골반 키 2,868개에서 지면 높이를 검사했다. 보정 전 대기 최저점은 -7mm, 걷기 최고 이격은 22.6mm였다. 보정 뒤 대기·걷기·웅크린 이동 최저점은 기본 크기에서 각 키마다 1mm이며 달리기는 최대 약 58mm로 공중 구간이 남는다. 키 사이 모든 순간의 무관통이나 실제 맵에서 이동 속도와 보폭의 일치는 미확인이다.
- 격리한 build/rig/test 사본에서 관련 테스트 67건 통과, 실패 0건이다. 신규 3건은 옵션 검증과 스킨·관절·클립·재질, 다리 회전을 검사한다. 최초 전체 가져오기 때 기존 person.glb 단계에서 UV 관련 오류 25줄이 있었고 새 모델을 별도로 다시 가져올 때 발생하지 않았다.
- 실제 Godot 창에서 대기와 이동 3종, 양쪽 얼굴 각도, 정면·후면을 확인했다. 생성 화면의 미리보기 인물만 검사용으로 교체해 크기를 확인했다. 선택 항목은 새 모델과 연결하지 않았다. 6m 카메라의 앞뒤는 별도 무대다. 창 입력 신호로 동작 4개, 얼굴 토글, 일시 정지·재개, 방향키·드래그, 종료를 확인했다.
- 고정 의상 모델의 원본 삼각형 수는 눈을 포함해 남성 66,560개, 여성 66,690개다. 기존 남성 미리보기 한 조합은 12,425개였다. 같은 창에서 캐시 후 생성·추가·첫 자세까지 4회 준비 후 20회씩 두 차례 중앙값은 기존 4.105/3.894ms, 고정 의상 0.284/0.349ms다. 기존은 옷 선택과 재질 설정도 포함하고 다른 Godot 작업도 실행 중이었다. GPU 비용이나 FPS 비교로 쓸 수 없다.
- 로컬 build/rig에 12초 영상, PNG, 검사 로그와 검토 창 바로가기가 있다. 전체 check.sh, 실제 멀티플레이, 군중 성능은 미확인이다. 커밋·병합·푸시는 하지 않았다.

