# 사실감 2단계 시험판: 실내 가구·소품

2026-12-04 · `art-real-furniture` · 기준 `art-real-env` `6d2e150` · 메인에 넣지 않는 비교용 · 여기 나온 숫자는 모두 임시(PROVISIONAL)

## 사용자가 정한 것

> "건물, 가구 에셋 퀄리티들 블렌더로 작업해서 좀 현실적으로 해줘" (2026-12-04)

앞서 정한 것: "2단계로 계속", "일단 그래픽 부담 없이 만들어봐". 건물은 다른 작업(`art-real-buildings` 쪽)이 맡고, 이 브랜치는 가구와 실내 소품만 다룬다. 층 목록(`layers.json`)·텍스처·셰이더·벽·지붕·마당·땅 코드는 건드리지 않았다.

## 한 일

- 기존 가구 11개를 다시 만들고, `assets/models/style_a/buildings/`에 있던 나머지 실내 소품 34개를 새로 만들었다. 모두 45개, Style A와 같은 이름·원점·크기(3 cm / 3 % 안)다. 이제 `style_a/buildings/`의 모든 GLB에 시험판 짝이 있다.
- 가구 더미·막힌 문은 main에 자기 모델이 없다(`StructureDressing`이 `dev_door`·`door_leaf`·`dev_cabinet`·`dev_crate`·`buildings/table`·`chair`·`stacked_boxes`와 상자 판자를 조합한다). 그래서 따로 만들지 않았고, 그 재료가 된 조각이 바뀌면서 같이 바뀐다. 게임 안에서 그 모습은 확인하지 못했다.
- 조각마다 불투명 그리기 1번(`rp_opaque` 한 면), 새 재질·새 텍스처 없음. 기존 층 33개와 정점 색만 쓴다. 충돌·서버·프로토콜·저장은 건드리지 않았다.
- 만드는 방법(`tools/blender/realpilot_env_furniture_kit.py`): 진짜 Bevel 모디파이어(모서리 4~8 mm, 굳힌 노멀), 둥근 "베개" 상자와 변위 함수(쿠션 꺼짐·이불 주름), 회전체·관·천·로프트, Style A 크기에 맞추기(축마다 13 % 넘으면 오류), Cycles AO(128 샘플, 0.45 m, 바닥 포함)를 정점 색에 곱하기.
- 한국 가정·가게 느낌: 싱크대(개수대·식기 건조대·가스레인지·냄비), 3인 패브릭 소파와 쿠션, 누빔 이불 침대, 철제 앵글 선반, 학교 책걸상(나무 상판+철제 다리, 공책·필통), 칠판, 철제 사물함, 약국 진열장(녹색 십자 간판), 마트 곤돌라(빨간 가격표 띠), 계산대(컨베이어·포스기), 주유기, 소형 해치백, 소방 펌프차.

## 숫자 (임시)

- 삼각형: 45개 합계 45,320 (Style A 17,788, 약 2.5배). 차량 2대(2,412 / 3,882)를 뺀 43개 평균 907. 가장 무거운 가구는 `conveyor` 2,088, `market_shelf` 1,768, `sofa` 1,574.
- 테스트의 한도: 가구 조각당 2,200, 차량 4,000, 차량 뺀 평균 1,500 (`tests/unit/realpilot_furniture_test.gd`).
- 가게 방 한 칸(조각 15개, 1600x900, RTX 2060, `tools/realfurn_view.gd` perf 모드, 240프레임):

| | Style A | 시험판 |
| --- | --- | --- |
| 가구 삼각형 | 6,276 | 11,750 |
| 프레임 삼각형(그림자 포함) | 19,652 | 35,958 |
| 그리기 호출 | 39 | 39 |
| GPU ms 중앙값 / p95 | 0.873 / 0.879 | 0.804 / 0.810 |
| 텍스처 메모리 | 115.8 MB | 122.5 MB |

- 같은 방 16칸(조각 240개): Style A 1.035 ms / 106 호출 / 171,452 삼각형, 시험판 0.961 ms / 105 호출 / 327,390 삼각형.
- 두 번씩 쟀고 값이 같았다. 다만 잴 때 다른 Godot 프로세스 3개(각 0.5~1 GB)와 Blender 1개가 같은 PC에서 돌고 있었다. 이 크기에서는 GPU 시간이 1 ms 안쪽이라 차이를 가릴 수 없고(시험판이 더 낮게 나온 것은 재질 차이로 보이나 확인하지 않았다), 삼각형이 약 1.9배, 그리기 호출은 같다는 것만 믿을 만하다. 실제 게임 화면·저사양 기기에서는 재지 않았다.

## 눈으로 본 평가

Godot에서 찍어서 모두 열어 봤다(1차 → 고침 → 2차). 그림은 `art/samples/realpilot/furniture/`: `sheet_A|B|C_before|after.png`(같은 카메라), `room_<home|shop|pharmacy|school|workshop|clinic|church|garage>_before|after.png`.

- 잘 된 것: 소파, 침대, 식탁·의자, 싱크대, 앵글 선반, 책걸상, 칠판, 사물함, 쇠창살, 커튼, 난로, 공작 기계, 컨베이어, 드럼통, 목재 더미, 소방차.
- 아직 어색한 것:
  - 건초(`hay_bales`): 짚 텍스처가 없어서 천(`fabric`) 층에 짚색을 입혔다. 자루나 쿠션처럼 보인다. `forest_floor`는 얼룩무늬 위장처럼 보여 버렸다. 구유(`pen`) 안의 건초는 아직 `forest_floor`다.
  - 종이 상자: 골판지 층이 없어 `fabric`을 썼다. 가까이서는 천 결이 보인다.
  - 흰 가전·철제(싱크대, 사물함, 계산대, 약국 카운터, 차, 소방차, 드럼통): 깨끗한 도장 금속 층이 없어 `plaster`를 썼다. 벽지처럼 약간 얼룩덜룩하고 금속 광택이 없다. 차 몸체가 때 탄 베이지로 보인다.
  - 유리: 진열장·차 유리는 어두운 `plastic` 색으로 흉내 냈다(투명하지 않음). 진열장 안이 잘 안 보인다.
  - 작업대 상판(`planks`)의 결이 비스듬히 보이는 곳이 있다. 나뭇결 방향을 조각마다 돌릴 수 없다(`wood_furniture`는 한 방향).
  - 진열 상품은 색 상자·병·캔 수준이다. 상표가 없어서 장난감 같다. 색은 2차에서 낮췄다.
  - 교회 의자(`pew`) 옆판이 밋밋하다. 카트 철망이 가늘어 멀리서 깜빡일 수 있다(움직이는 화면에서 보지 않았다).
  - 병원 침대 시트가 매트리스와 겹치던 것은 2차에서 올려 고쳤으나 가까이서 다시 확인하지 않았다.
  - 대조표 C는 캐노피 때문에 칸이 커서 작은 조각이 작게 찍혔고, 대조표의 이름표가 조각과 겹친 곳이 있다(그림 도구 문제).

## Poly Haven 모델 (조정자가 중간에 전달, 사용자 승인)

`D:/LAST-HAVEN/Project-ZSS-downloads/polyhaven/models/`의 16개를 크기·삼각형 수로 먼저 걸렀다. Style A 크기와 비율이 맞는 것은 `sofa_02`(1.81 x 0.82 x 0.71 m, 2,728 삼각형)와 `SchoolDesk_01`+`SchoolChair_01` 정도였다. 나머지는 비율이 많이 다르거나(`metal_office_desk` 2.0 m, `drawer_cabinet`, `wooden_bookshelf_worn`, `plastic_monobloc_chair_01`), 줄이면 망가질 모양이거나(`old_bed_frame` 5만 삼각형의 가는 관 → 700), 이미 상자 모양이라 얻을 게 없었다(`cardboard_box_01`, `plastic_crate_01`). `trashbag`·`metal_trash_can`·`medical_box`·`electric_stove`는 맞는 Style A 조각이 없다.

두 개를 `tools/blender/realpilot_env_furniture_ph.py`로 실제로 만들어 봤다(가져오기 → 1,500 삼각형으로 줄이기 → 원본 색 텍스처를 흐리게 정점 색으로 굽기 → 공용 층 배정 → 크기 맞추기 → AO). 결과(`polyhaven_trial_not_used.png`):

- `sofa_02`: 곡선 다리의 서양식 검은 앤틱 소파라 한국 가정집과 안 맞고, 원본 텍스처 없이는 거의 검은 덩어리다. 직접 만든 3인 패브릭 소파가 낫다.
- 책걸상: 책상은 괜찮았으나 의자가 줄이는 과정에서 톱니처럼 깨졌고 미국식 모양이다. 직접 만든 쪽이 낫다.

그래서 **하나도 쓰지 않았다**. 저장소의 GLB는 전부 직접 만든 것이다. 스캔 모델의 장점은 텍스처인데 "조각별 텍스처 금지" 조건에서는 그 장점이 사라진다. 스크립트는 나중에(가죽 층이 생기거나 조각별 텍스처를 허용하면) 다시 시험할 수 있게 남겼다. 원본이 없으면 메시지를 내고 아무것도 바꾸지 않는다.

## 건물 작업에 부탁할 텍스처 층

- 가죽(`brown_leather`, 추가 예정이라고 들음)을 쓸 조각: `buildings/sofa`(몸체·쿠션), `buildings/chair`(방석), `buildings/clinic_bed`(비닐 매트리스).
- 깨끗한 도장 금속/에나멜(가전·사물함·차·소방차·드럼통·주유기): 지금 `plaster` 대용.
- 스테인리스/헤어라인 금속(싱크대 상판·개수대·카트·손잡이).
- 골판지(상자).
- 짚/건초.
- 고무(타이어·컨베이어 벨트): 지금 민무늬 `plastic`.
- `wood_furniture`를 90도 돌린 층(세로결 문짝·다리).
- 가구용 유리(진열장·차): 지금 건물 유리 층을 쓰지 않고 어두운 색으로 대신했다. 건물 유리 셰이더를 가구에 써도 되는지 알려 주면 바꿀 수 있다.

## 건물 작업과 겹칠 수 있는 곳

- `tests/unit/realpilot_env_test.gd`를 세 줄 고쳤다: 가구·차량은 `realpilot_furniture_test.gd`의 한도를 쓰게 했고(기존 1,200 한도를 넘는 조각이 12개), "시험판에 없는 조각" 검사를 `buildings/fire_engine`에서 `roof_tile`로 바꿨다(소방차가 이제 시험판에 있다). 병합 때 충돌할 수 있다.
- `buildings/pump`, `buildings/canopy`(주유소)는 실외 조각이지만 `style_a/buildings/`에 있어서 같이 만들었다. 건물 쪽에서도 만들었다면 한쪽을 고르면 된다.
- `tests/test_tiers.cfg`에 한 줄, `assets/models/realpilot/env/LICENSES.md` 끝에 한 절을 덧붙였다.

## 다시 만드는 명령

```
B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"
"$B" -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_furniture2.py
"$B" -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_furniture3.py
"$B" -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_furniture4.py
# 일부만: ... -- --only sofa,bed
# 그림: ZSS_REALFURN_MODE=sheet|room|perf ... --script res://tools/realfurn_view.gd (파일 머리말 참고)
```

`tools/blender/realpilot_env_furniture.py`(옛 11개)는 돌리면 새 조각을 옛 모양으로 덮어쓴다. 도구가 색·잡음 함수를 거기서 가져다 써서 지우지 않고 머리말에 표시만 했다.

## 확인하지 못한 것

- 실제 게임 화면(게임 카메라·조명·수색 후 어두워짐·잠긴 문 가구 더미)에서는 보지 않았다. 수색 어두워짐은 공용 재질이 인스턴스 색을 곱하는 방식이라 그대로 될 것으로 보지만 이 조각들로 직접 확인하지 않았다.
- 폰·저사양 기기 성능, 움직이는 화면에서의 깜빡임(가는 철망·창살).
- `before` 방 그림 8장 가운데 `home`만 열어 봤다(나머지는 Style A 그대로라 생략).
- AO는 Cycles 무작위 샘플이라 다시 만들면 GLB 바이트가 조금 달라질 수 있다(같은지 비교하지 않았다).
