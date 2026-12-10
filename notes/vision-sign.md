# vision-sign: 내 건물 간판 글자가 방을 가리는 것 (2026-12-10)

- 브랜치 `vision-sign`(main `375649a`에서), 작업 폴더 `Project-ZSS-wt-vsign`.
- 사용자 지시: "계속 작업해", 다음 작업으로 "간판 글자 가림 고치기"를 고름.

## 찾은 것

- vision-los·settings-menu를 main에 넣은 뒤 실제 창(RTX 2060, 1280×720, 부산 맵)으로 상가 "아람 낚시프라자"(`gen_p11_p12_8`, 문 타일 (556, 649))에 들어가 봤다. 기본 카메라 높이에서 가게 간판 글자(Label3D)가 카메라와 플레이어 사이에 크게 떠서 방 가운데를 가렸다(`art/samples/vision/sign_before_inside.png`). 벽·판자는 시야의 자르기로 잘리지만 간판 글자는 자르는 대상이 아니었다. 다듬기 때의 그림(`polish_c_inside`)은 카메라를 높여 찍어 간판이 화면 구석에만 있었다.

## 한 일

- `BusanTerrainVisuals._update_signs`: 시야가 넘기는 내 건물 사각형(바깥벽 고리 1타일 포함, `set_cut_area`) 안에 매달린 간판에는 글자를 주지 않는다. 간판은 벽에서 0.16m 밖이라 그 사각형 안에 든다. `set_cut_area`가 바뀌면 간판을 다시 고른다.
- 재현 테스트: `busan_terrain_visuals_test.gd::test_the_shell_over_the_player_is_taken_away_and_near_signs_have_text` 끝에 "가게 사각형을 넘기면 그 간판 글자가 없고, 비우면 돌아온다". 고치기 전에 실패하는 것을 확인했다(`inside the shop its own sign has no text: expected false`).
- docs/11 §2.22에 "내 건물 간판" 한 줄.
- 그림: `sign_before_inside.png`(고치기 전, main 375649a), `sign_after_inside.png`(같은 자리, 글자 없음), `sign_after_outside.png`(나오면 글자가 돌아옴).

## 정한 것 (에이전트, 임시)

- 내 건물 바깥벽 고리 안에 걸린 다른 건물의 간판(1타일 골목 건너 바로 마주 보는 가게 등)도 안에 있는 동안 글자가 빠질 수 있다. 안에서는 어차피 그 글자를 볼 일이 거의 없어 이 방식(사각형)을 택했다. 건물 ID로 정확히 가르려면 시야 쪽 알림(`cut_area_changed`)에 건물 ID를 더해야 한다.

## 확인하지 못한 것

- 간판 판자(사진 세트의 흰 판)가 잘린 자리의 모습은 따로 보지 않았다(다른 부품처럼 잘린다).
- 2층 이상, 절차 생성 맵(간판 없음), 그림체 A 세트는 보지 않았다.

## 검사 (2026-12-10)

- `tools/run_tests.sh --filter=busan_`: 91개 통과·실패 0(고친 뒤).
- `tools/check.sh` 1번: 종료 코드 0, 테스트 1895개 통과·실패 0, "resources still in use" 없음, "all checks passed"(3535초, 다른 세션의 headless Godot가 같은 PC에서 돌던 중).
