# f17-firearms: 총기·부착물 (F-17 + F-26)

브랜치 `f17-firearms`, 기준 `8b42c77`. 그림은 `f17-gun-art`(Antigravity)가 따로 만든다.

## 사용자 결정 (원문)

- 2026-12-11 다음 기능: "F-17 총기·투척 (Recommended)".
- 2026-12-11 범위: "총부터 나눠서 (Recommended)" — 활·석궁·새총과 투척은 뒤 티켓.
- 2026-12-11 조작: "우클릭 조준 + 좌클릭 발사 (Recommended)".
- 2026-12-11 내구도: "닳음, 발사 300~1000발 (Recommended)".
- 2026-12-11 NPC 오인 사격: "맞힘 (Recommended)".
- 2026-12-12 "총 종류를 그정도로 잡아두고 총 여러 모델을 만들자 그리고 능력치 다르게 하고, 부착물도 파밍해서 호환되는 총에 붙일 수 있게"
- 2026-12-12 모델 수: "종류당 4~5개, 약 35정". 이름: "가상 이름 (Recommended)". 탄약: "구경별 6종 (Recommended)". 그림: "이번에 모델까지".
- 2026-12-12 "그림 모델은 antigravity랑 같이 작업해"
- 2026-12-28 "총기들 고증을 10점까지 끌어올려봐", "부착물도". 고른 답: 실총 성능은 "연사 속도와 장탄 수 (Recommended)", "관통 (Recommended)", "거리별 위력 감소 (Recommended)", "7.62mm 탄 나누기". 부착물 방식은 "이대로 진행 (Recommended)"(13종 전부, 총포사·경찰서·무기고, 소지품에서 골라 옷 입는 키로 달고 떼기, 2~4초, 남에게도 보임, 부서지면 돌려받음, 확장 탄창은 그 총의 탄창을 길게). 조준경은 "조준경 속 화면 (Recommended)". 총소리는 "D드라이브에 받아서 넣어".

## 2026-12-12에 정한 것 (에이전트, PROVISIONAL)

- 부착물 자리는 F-26 목록의 다섯 곳: 총구(`muzzle`)·위(`top`)·아래(`under`)·탄창(`magazine`)·개머리(`stock`). 목록의 "총열(사거리)"은 따로 자리를 두지 않고 긴 총열을 **총구 자리**에 둔다(소음기와 둘 중 하나). 계획 보고에서는 6곳이라고 했던 것을 줄였다.
- 개머리 자리는 개머리판이 없는 총(기관단총·단축 소총·단축 산탄총)에만 있다. 개머리판이 붙은 총에 또 붙일 그림이 어색해서다.
- 아래 자리는 손잡이·레이저·전술 조명 중 하나.
- 총이 여럿이면 인벤토리 커서가 가리키는 총, 아니면 가장 앞 칸의 총.
- 장전은 조준 중 R(조준하지 않을 때 R은 눕기 그대로).

## 2026-12-12 1단계 구현에서 정한 것 (에이전트, PROVISIONAL, docs/15 §39)

- 탄창의 탄 수는 총 아이템의 `ItemInstance.loaded_rounds`. 0이 아닐 때만 저장하는 선택 필드라 아이템 스키마 버전은 1 그대로(F17-004).
- 발사·장전은 저장을 예약하지 않는다(내구도 변화와 같다, F17-005). 발사 간격·반동 쌓임·진행 중 장전은 저장하지 않는다(F17-006).
- 내구도는 쏜 발마다 1회(빗나가도). 부서진 총은 남은 탄과 함께 사라진다(F17-017·018).
- 벽 판정은 사수 → 대상 중심 직선 하나. 빗나간 알의 끝점은 이분 탐색 8번(F17-008).
- NPC가 맞으면 열상. 플레이어는 맞지 않고 알이 지나간다(F17-009).
- 사격 숙련 경험치, 부상·지침에 따른 조작 배율, 스태미나 비용은 넣지 않았다(F17-011).
- 요청 한도: 발사 18/s·버스트 18(2026-12-28에 24로), 장전 4/s·버스트 4(F17-007).
- 루팅 하위 표에 `firearms_police`·`ammo_police`를 더했다(지시서의 4개 + 2개). 경찰서에 권총·펌프·기관단총 일부·9mm·12게이지만 나오게 하려면 민간·군용 표를 그대로 쓸 수 없었다(F17-013).
- 조준 버튼은 `ClientPresentationSettings.aim_mouse_button`(오른쪽). 장전은 새 키를 만들지 않고 조준 중의 눕기 키(R)다. 건축 모드에서는 조준이 꺼진다(F17-014).
- 화면은 임시 모양: 조준선과 퍼짐 선, 총구 섬광 0.05초, 궤적 선 0.1초, 손의 총 0.8초(그림이 없으면 상자). 실제 창 확인은 조정자 몫.
- 병합 조건: 총·탄약 아이템 41개의 GLB(`f17-gun-art`)가 들어오기 전에는 `ground_transfer_presentation_test.gd`의 "아이템 정의마다 모델" 검사가 실패한다.

## ID 목록 (그림·규칙 공통 계약)

자리 약자: M 총구, T 위, U 아래, G 탄창, S 개머리.

| # | ID | 이름 | 종류 | 탄 | 자리 |
|---|---|---|---|---|---|
| 1 | `gun_p9_compact` | P9 경량 권총 | pistol | 9mm | M T U G |
| 2 | `gun_k17_service` | K17 제식 권총 | pistol | 9mm | M T U G |
| 3 | `gun_k45_military` | K45 군용 권총 | pistol | .45 | M T U G |
| 4 | `gun_ds9_target` | DS9 표적 권총 | pistol | 9mm | M T U G |
| 5 | `gun_hx45_heavy` | HX45 대형 권총 | pistol | .45 | T U G |
| 6 | `gun_r6_snub` | R6 스너브 리볼버 | revolver | .357 | U |
| 7 | `gun_r6_service` | R6 제식 리볼버 | revolver | .357 | T U |
| 8 | `gun_r8_longbarrel` | R8 롱배럴 리볼버 | revolver | .357 | M T U |
| 9 | `gun_rx_hunter` | RX 사냥용 리볼버 | revolver | .357 | T U |
| 10 | `gun_v9_compact` | V9 콤팩트 기관단총 | smg | 9mm | M T U G S |
| 11 | `gun_t9_tactical` | T9 전술 기관단총 | smg | 9mm | M T U G S |
| 12 | `gun_c45_smg` | C45 기관단총 | smg | .45 | M T U G S |
| 13 | `gun_q9_machine_pistol` | Q9 기관권총 | smg | 9mm | M U G |
| 14 | `gun_h7_bolt` | H7 볼트액션 소총 | hunting_rifle | 7.62 | M T U |
| 15 | `gun_l9_lever` | L9 레버액션 소총 | hunting_rifle | 7.62 | T U |
| 16 | `gun_h30_semi` | H30 반자동 사냥 소총 | hunting_rifle | 7.62 | M T U G |
| 17 | `gun_hm_mountain` | HM 산악 소총 | hunting_rifle | 7.62 | M T |
| 18 | `gun_c10_classic` | C10 클래식 소총 | hunting_rifle | 7.62 | T U |
| 19 | `gun_s308_precision` | S308 정밀 소총 | sniper_rifle | 7.62 | M T U G |
| 20 | `gun_s24_marksman` | S24 지정사수 소총 | sniper_rifle | 7.62 | M T U G |
| 21 | `gun_dr_semi_sniper` | DR 반자동 저격소총 | sniper_rifle | 7.62 | M T G |
| 22 | `gun_tl_longshot` | TL 장거리 저격소총 | sniper_rifle | 7.62 | M T U |
| 23 | `gun_cr7_carbine` | CR-7 카빈 | assault_rifle | 5.56 | M T U G |
| 24 | `gun_kr5_rifle` | KR-5 돌격소총 | assault_rifle | 5.56 | M T U G |
| 25 | `gun_bp3_bullpup` | BP-3 불펍 소총 | assault_rifle | 5.56 | M T U G |
| 26 | `gun_ars_short` | AR-S 단축 소총 | assault_rifle | 5.56 | M T U G S |
| 27 | `gun_kr62_rifle` | KR-62 돌격소총 | assault_rifle | 7.62 | M T U G |
| 28 | `gun_sg6_pump` | SG-6 펌프 산탄총 | pump_shotgun | 12ga | M T U |
| 29 | `gun_sg5_field` | SG-5 야외용 산탄총 | pump_shotgun | 12ga | M T U |
| 30 | `gun_sgs_short` | SG-S 단축 산탄총 | pump_shotgun | 12ga | U S |
| 31 | `gun_sgt_tactical` | SG-T 전술 산탄총 | pump_shotgun | 12ga | T U |
| 32 | `gun_db_side_by_side` | 수평 쌍열 산탄총 | double_shotgun | 12ga | (없음) |
| 33 | `gun_db_over_under` | 상하 쌍열 산탄총 | double_shotgun | 12ga | T |
| 34 | `gun_db_sawn_off` | 소드오프 쌍열 산탄총 | double_shotgun | 12ga | (없음) |
| 35 | `gun_db_coach` | 코치 쌍열 산탄총 | double_shotgun | 12ga | U |

부착물:

| ID | 이름 | 자리 | 맞는 종류 |
|---|---|---|---|
| `att_suppressor_pistol` | 권총·기관단총 소음기 | M | pistol, smg |
| `att_suppressor_rifle` | 소총 소음기 | M | hunting_rifle, sniper_rifle, assault_rifle |
| `att_long_barrel` | 긴 총열 | M | pistol, revolver, hunting_rifle, sniper_rifle, pump_shotgun |
| `att_red_dot` | 레드 도트 | T | pistol, revolver, smg, assault_rifle, pump_shotgun, double_shotgun |
| `att_scope_2x` | 2배 조준경 | T | smg, hunting_rifle, sniper_rifle, assault_rifle, pump_shotgun |
| `att_scope_4x` | 4배 조준경 | T | hunting_rifle, sniper_rifle, assault_rifle |
| `att_scope_8x` | 8배 조준경 | T | hunting_rifle, sniper_rifle |
| `att_vertical_grip` | 수직 손잡이 | U | smg, assault_rifle, pump_shotgun, sniper_rifle |
| `att_laser_sight` | 레이저 사이트 | U | 전부 |
| `att_tactical_light` | 전술 조명 | U | 전부 |
| `att_ext_mag_pistol` | 확장 탄창(권총·기관단총) | G | pistol, smg |
| `att_ext_mag_rifle` | 확장 탄창(소총) | G | hunting_rifle, sniper_rifle, assault_rifle |
| `att_stock` | 접이식 개머리판 | S | smg, assault_rifle, pump_shotgun |

탄약: `ammo_9mm`, `ammo_45`, `ammo_357`, `ammo_556`, `ammo_762`(.308), `ammo_762x39`(2026-12-28에 KR-62용으로 나눔), `ammo_12ga`.

## 2026-12-12 실사판 총 그림
- 사용자: "좀 더 실사 총 처럼 가능할까 트리포 사용해서" → Tripo는 총을 내용 심사로 거절(`moderation_rejected`). 조정자가 대안 셋을 냈고 사용자가 "1"(Antigravity + Blender, 기존 실사판 사진 텍스처 층 방식)을 골랐다.
- 실사판 GLB는 `assets/models/realpilot/env/items/<id>.glb`(브랜치 f17-gun-art, 지시서 zss-checks/ticket_f17_gun_art_round3.md). 기존 layers.json 56칸이 다 차서 새 층 없이 steel·plastic·rubber·wood_furniture 등을 정점 색으로 어둡게 해 쓴다.
- 바닥 아이템은 `StyleAModels.mesh_for`가 이미 실사판을 먼저 찾는다. 손에 쥔 총은 `StyleAActor.firearm_model()`이 실사판 설정일 때 실사판 메시를 먼저 쓰도록 고쳤다. 부착물 소켓은 그림체 A GLB에서 읽는다(같은 원점·크기).
- 2026-12-12 3회차 실사판 렌더를 보고 사용자가 "A"를 골랐다. 4회차(zss-checks/ticket_f17_gun_art_round4.md)는 총 35정만 그림체 A와 같은 크기 규칙을 풀고 실제 비율(길이 범위 검사)로 다시 잡는다. 실사판 총 GLB가 자기 소켓 빈 오브젝트를 가진다. 그래서 부착물 단계에서는 실사판 설정일 때 소켓을 실사판 GLB에서 읽어야 한다(그림체 A 소켓과 위치가 다르다).

## 2026-12-12 CC0 모델·1인칭·총기 고증
- 사용자: "이 모델들 다 다운받아서 활용해줘 조금 더 디테일 하게 다듬어주고" (3dmodelscc0 itch.io 팩 8개). 고른 답: 총 "8정 바탕 변형 (Recommended)", 텍스처 "모델별 텍스처 1K (Recommended)", 다른 팩 "근접 무기 21개, 음식 10개, 도시·산업 소품 41개, 폭발물·SF 소품". 원본은 `<downloads>/3dmodelscc0/`(저장소 밖)에 있다.
- 게임 코드: `StyleAModels.cc0_scene_for()`가 추가됐고, `mesh_for`의 순서는 CC0(`assets/models/realpilot/cc0/<asset>.glb`, 자체 텍스처) → 공유 층 실사판 → 그림체 A다. 손에 쥔 총(`firearm_model`)과 근접 무기(`_weapon_model`)도 CC0를 먼저 찾는다. 시험: tests/unit/cc0_models_test.gd.
- 사용자: "총기 영상 봐서 약실이든 장전이든 총기 고증을 디테일 하게 살려줘 1인칭 시점에서 잘 보이게, 나중에 쵱기 살펴보기 동작을 넣을 예정이니까 거기에서도 총기 점검하는 모션을 넣어야해". 고른 답: 시점 "1인칭/3인칭 전환", 순서 "시험판 2정 먼저 (Recommended)", 애니메이션 "블렌더 키 프레임 해보고 어색하면 혼합".
  - 3인칭 기준(docs/00)이 바뀌므로 ADR이 필요하다. 1인칭 팔 모델, 부품이 나뉜 총 모델(뷰모델), 장전·약실 확인·살펴보기 애니메이션은 별도 작업으로 하고, 권총 1정·소총 1정 시험판부터 한다.
- 2026-12-12 Godot 4.7.2가 Blender 5.3이 GLB 안에 쓴 기본색 JPEG를 읽지 못했다("Couldn't load image index '2'", 48개 모두). ImageMagick으로 다시 인코딩하면 읽힌다. 그래서 `node tools/glb_reencode_jpeg.mjs <glb>...`를 만들어 cc0 GLB 48개에 적용했고, 그 뒤 가져오기 오류 0이다. CC0 GLB를 새로 만들면 이 도구를 꼭 거친다.

## 2026-12-12 전체 검사 뒤 정한 것
- realpilot_env_test 가 CC0 를 먼저 고르는 StyleAModels.mesh_for 대신 RealPilotEnv.mesh_for 로 실사판 조각을 직접 검사한다.
- 4회차 실사판 총·부착물(items/gun_*, items/att_*)은 삼각형 상한 6000, 그림체 A 대비 경계 허용 25%(조정자 임시값). 근거: 사용자 선택 "A"(실제 비율로 다시 깎기)로 길이가 최대 13.5cm 다르다.
- 캡처 도구 tools/realpilot_view.gd 에 firearm 모드 추가(ZSS_REALPILOT_GUNS). 손에 든 총은 조준·들기 자세가 없어 대기 자세에서 옆을 향한다(다음 작업: 1인칭/3인칭 시험판).
