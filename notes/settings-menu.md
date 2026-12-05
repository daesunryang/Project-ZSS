# settings-menu 작업 메모

## 2026-12-05

- 사용자 요청: "설정기능도 만들어주고". 화면에 무엇을 넣을지는 말하지 않았다. 조정자 지시에 따라 PC 게임의 보통 설정 화면(조작·카메라·화면·소리·글자·UI)을 만들고, 기본값은 전부 지금까지의 게임 그대로, 범위는 임시로 정했다(docs/15 §37 SET-01~21, [사용자 확인 필요]).
- 결정 기록은 docs/00 ADR-031, 화면 설명은 docs/11 §22, §7에 상태 한 줄.
- 브랜치 `settings-menu`(main `ec96b7b`에서), 작업 폴더 `Project-ZSS-wt-settings`.

### 만든 것

- `SettingsMenu`(`scenes/ui/settings_menu.tscn` + `scripts/presentation/settings_menu.gd`): 코드로 짓는 화면. Esc로 열고 닫는다. 대화 중이면 Esc가 대화를 먼저 끝내고, 캐릭터 만들기 화면이 열려 있으면 열리지 않는다(`other_panel_takes_key`). 닫는 Esc를 누르고 있는 동안은 게임 입력을 막아 같은 누름이 게임에 닿지 않게 했다(`blocks_game_input`).
- `UserSettings`(값과 ConfigFile 형식), `UserSettingsController`(기본값·불러오기·저장·적용 순서), `UserSettingsApplier`(게임에 넣기), `KeyBindingCatalog`(키 42개, 규칙, 한국어 이름), `SettingsMenuSettings`(+ `.tres`, 모든 수치), `SettingsMenuTheme`(Noto Sans KR, 판·단추·탭 모양).
- `ClientView`에는 훅만 넣었다: 시작할 때 설정을 읽어 카메라·표시 설정의 사본을 쓰게 하고, 마우스 이동을 반전 규칙에 통과시키고, 화면이 열린 동안 입력을 끊고 정지 의도를 한 번 보내고, 화면을 HUD 위 CanvasLayer(10)에 붙인다. 시야 작업(`vision-los`)이 같은 파일의 `_unhandled_input`·`_update_camera`를 고치므로 그 안의 변경은 한 줄(`_user_settings.mouse_look_delta(motion.relative)`)뿐이다.
- `ClientInputActions.rebind_key`·`bound_key`, `BuildPresentation`의 HUD 키 안내를 실제로 묶인 키로.
- `tools/capture_walk.gd`에 `key:`, `settings:`, `settingsscroll:`, `rebind:`, `uiscale:` 단계.
- 시험: `tests/unit/key_binding_catalog_test.gd`, `tests/unit/user_settings_test.gd`, `tests/unit/settings_menu_test.gd`, `tests/integration/settings_menu_view_test.gd`(모두 p1).

### 정한 것 (에이전트, 임시)

- 적용 단추를 두지 않고 바꾸는 즉시 적용, 닫을 때 저장(가장 흔한 PC 게임 방식, SET-03).
- 겹치는 키는 거절하고 자동으로 맞바꾸지 않는다(SET-07). 까닭을 한국어로 보여 준다.
- 화면이 없는 실행은 설정 파일을 읽지도 쓰지도 않는다: 시험과 스모크 클라이언트가 늘 같은 기본값으로 돈다.
- 명령줄 창 옵션이 있으면 파일의 창 모드·크기를 쓰지 않는다: 캡처 도구가 정한 크기가 이긴다.
- 글자·UI 크기를 100%보다 키울 때는 캔버스 1120×630을 남기는 만큼만: 1280×720에서 HUD 칸이 겹치지 않게.
- 글꼴: 설정 화면만 설치된 Noto Sans KR(SystemFont). 프로젝트에 글꼴 파일이 없고 HUD는 시스템 대체 글꼴을 쓴다. 글꼴 파일을 싣는 일(라이선스·크기)과 HUD 글꼴 통일은 하지 않았다. [사용자 확인 필요]
- 소리 버스 `SFX`·`Music`은 없으면 만든다. 지금 게임에는 소리가 하나도 없다.
- 넣지 않은 것: 자막, 컨트롤러, 마우스 단추·휠 재지정, 분위기 화면 셰이더 켜기·끄기(이 프로젝트에 없다), 밝기·감마, 언어, 색약 모드.

### 고친 것과 확인 (2026-12-05, 같은 날 뒤)

- 명령줄 창 판별을 바꿨다: `OS.get_cmdline_args()`에는 `--resolution`·`-f` 같은 엔진 옵션이 들어오지 않아 1920×1080 캡처가 1280×720으로 줄어들었다. 이제 시작할 때 창 크기·모드가 프로젝트 설정(1280×720 창)과 다르면 "명령줄이 정했다"로 보고 저장된 창 모드·크기를 다음 실행까지 미룬다(`UserSettingsApplier.window_chosen_outside`). 위 "명령줄 창 옵션이 있으면" 줄은 이 방식으로 읽는다. 사용자가 프로젝트 설정과 같은 크기를 명령줄로 주면 구별하지 못하지만 그때는 결과가 같다.
- 판 모양: 슬라이더 줄이 안 보이던 것(줄·채움 스타일 추가), 체크 상자가 단추 모양을 물려받아 줄 전체가 눌린 것처럼 보이던 것(CheckBox 전용 스타일과 그린 체크 아이콘), 탭을 바꿔도 남던 안내 글, "새 키를 누르세요"가 칸을 넘치던 것.
- 설정 파일 읽기에서 없는 키를 `get_value(.., null)`로 읽으면 엔진이 ERROR를 찍어 시험이 실패했다: `has_section_key`로 먼저 본다.
- 캡처: `art/samples/settings/` 26장(1280x720_, 1920x1080_ 각 00~12: 게임, 조작 위·키 목록 셋·맨 아래, 키 기다림, 겹친 키 거절, 카메라, 화면, 소리, 글자·UI, 130%, 닫은 뒤). 모두 열어 봤다. 1920은 창 크기 칸이 꺼지고 명령줄 안내가 나온다. 130%는 1280에서 114%까지만 적용(겹침 방지), 1920에서 130%.
- 확인하지 못한 것: 컨트롤러, 폰·터치, 여러 모니터, 실제 소리(게임에 소리가 없다), 전체 화면(독점)과 창 없는 전체 화면을 실제로 오가며 찍지 않았다, 고해상도 DPI 배율, Noto Sans KR이 없는 PC(대체 글꼴로 나온다), 마우스 단추·휠 재지정(넣지 않음).
- `tests/test_tiers.cfg`·`tests/test_changes.cfg`는 파일 끝에 붙였다. `vision-los`도 끝에 붙이면 합칠 때 충돌이 날 수 있다(둘 다 남기면 된다). docs 번호(ADR-031, docs/11 §22, docs/15 §37)도 다른 브랜치와 겹치면 합칠 때 다시 매긴다.
