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
